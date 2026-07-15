# libreoffice.yazi

Support office files preview via libreoffice

# Requirement

- Yazi 25.5.28
- libreoffice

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
