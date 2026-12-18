# libreoffice.yazi

Support office files preview via libreoffice

# Requirement

- Yazi 25.5.28 or newer
- [`pdftoppm`](https://poppler.freedesktop.org/) (poppler) to rasterize pages
- One of the following renderers (tried in this order):
  1. **libreoffice-rs** (recommended, small and fast): `cargo install libreoffice-pure`
     (provides `libreoffice-pure` / `libreoffice-rs`).  Converts in milliseconds.
  2. **LibreOffice** (`libreoffice` / `soffice`), used as a fallback.

The document is converted to PDF and the page is rendered with `pdftoppm`, so
`seek` (default `J`/`K`) flips through pages/slides.

## Known limitations of libreoffice-rs for `.pptx`

docx/xlsx previews are generally good.  For slides, libreoffice-rs does not yet
draw table grids, preset shapes other than rectangle/ellipse/line (stars,
arrows, ...), rotation, or connectors, and shows a placeholder date footer.
Install LibreOffice if you need exact slide rendering; it will be used only
when libreoffice-rs is not found.

# Config

Add below in `yazi.toml`

```toml
[plugin]
  # Preview the hovered file.
  prepend_previewers = [
    { url = "*.{doc,docx,xls,xlsx,ppt,pptx,odt,ods,odp}", run = "libreoffice" },
  ]

  # Convert visible files in the background before they are hovered.
  # Without these rules, `peek()` must wait for LibreOffice to finish the
  # conversion of each file.
  prepend_preloaders = [
    { url = "*.{doc,docx,xls,xlsx,ppt,pptx,odt,ods,odp}", run = "libreoffice", prio = "low" },
  ]
```
