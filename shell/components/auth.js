.pragma library

// Pure auth conversation state shared by the lockscreen (PAM), the greeter
// (greetd) and the polkit agent (AuthFlow). Each backend adapter feeds it
// events; AuthCard only draws it. Unit-tested in tests/qml/tst_auth.qml.
//
// state = {
//   phase:    "idle" | "prompting" | "submitting" | "failed" | "succeeded",
//   prompt:   "Password:" (placeholder for the field),
//   echo:     false (true = visible input, e.g. a username prompt),
//   message:  "" (the message line under the field),
//   isError:  false,
//   failures: 0 (counts failed attempts; AuthCard shakes when it grows),
// }
//
// idle ─begin→ submitting ─prompt→ prompting ─submit→ submitting
//                                                 ├─fail→ failed ─prompt→ prompting
//                                                 └─succeed→ succeeded
// A backend that restarts after a failure sends `prompt` again; the error stays
// on the message line until the next submit, info message or success.

function initial() {
    return {
        phase: "idle",
        prompt: "",
        echo: false,
        message: "",
        isError: false,
        failures: 0
    };
}

function with_(s, changes) {
    return Object.assign({}, s, changes);
}

// The backend was started and is waiting for its first prompt.
function begin(s) {
    return with_(s, {
        phase: "submitting",
        prompt: "",
        echo: false
    });
}

// The backend wants a response. Keeps a failure message visible.
function prompt(s, text, echo) {
    if (s.phase === "succeeded")
        return s;
    return with_(s, {
        phase: "prompting",
        prompt: cleanPrompt(text),
        echo: !!echo
    });
}

function info(s, text) {
    return with_(s, {
        message: String(text || ""),
        isError: false
    });
}

function error(s, text) {
    return with_(s, {
        message: String(text || ""),
        isError: true
    });
}

// One backend message (PAM/greetd shape): prompts when a response is needed,
// else an info or error line.
function onMessage(s, text, isError, responseRequired, echo) {
    if (responseRequired)
        return isError ? prompt(error(s, text), "", echo) : prompt(s, text, echo);
    return isError ? error(s, text) : info(s, text);
}

function canSubmit(s) {
    return s.phase === "prompting";
}

// The user pressed Enter. Ignored unless a prompt is open (double Enter).
function submit(s) {
    if (!canSubmit(s))
        return s;
    return with_(s, {
        phase: "submitting",
        message: "",
        isError: false
    });
}

function fail(s, text) {
    if (s.phase === "succeeded")
        return s;
    return with_(s, {
        phase: "failed",
        message: String(text || "") || "Authentication failed",
        isError: true,
        failures: s.failures + 1
    });
}

function succeed(s) {
    return with_(s, {
        phase: "succeeded",
        message: "",
        isError: false
    });
}

// "Password: " → "Password". Empty prompts read "Password".
function cleanPrompt(text) {
    const t = String(text || "").trim().replace(/:$/, "").trim();
    return t === "" ? "Password" : t;
}

// Caps-lock guess from one typed character: true/false when the key says so,
// null for keys that do not tell (digits, symbols, uncased letters).
function capsFromKey(text, shift) {
    if (typeof text !== "string" || text.length !== 1)
        return null;
    const up = text.toUpperCase(), low = text.toLowerCase();
    if (up === low)
        return null;
    const isUpper = text === up;
    return shift ? !isUpper : isUpper;
}
