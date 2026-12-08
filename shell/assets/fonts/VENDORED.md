# Vendored fonts

`MaterialSymbolsRounded-capslock.ttf` holds two glyphs from Google's Material Symbols Rounded (Apache-2.0, `LICENSE`): `shift_lock` (U+F7AE) and `shift_lock_off` (U+F483). These are the Caps Lock icons DMS uses. It is a static instance at FILL=0, GRAD=0, opsz=24, wght=400, made with fontTools:

```sh
python3 -m fontTools.varLib.instancer 'MaterialSymbolsRounded[FILL,GRAD,opsz,wght].ttf' FILL=0 GRAD=0 opsz=24 wght=400 -o inst.ttf
python3 -m fontTools.subset inst.ttf --unicodes=U+F483,U+F7AE --layout-features= --no-hinting --output-file=MaterialSymbolsRounded-capslock.ttf
```
