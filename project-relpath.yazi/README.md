# project-relpath.yazi

Copy the path of the hovered (or selected) file(s) relative to the project root.

The project root is fixed for the whole session: the nearest ancestor containing `.git`
of the directory yazi was started in, or that start directory if there is no `.git`.
Paths outside the root fall back to the absolute path.

Note: `c p` overrides yazi's built-in "copy full path" binding.

## Installation

```sh
ya pkg add tshanli/yazi-plugins:project-relpath
```

## Configuration

`init.lua` (records the starting directory):

```lua
require("project-relpath"):setup()
```

`keymap.toml`:

```toml
[[mgr.prepend_keymap]]
on = ["c", "p"]
run = "plugin project-relpath"
desc = "Copy path relative to project root"
```
