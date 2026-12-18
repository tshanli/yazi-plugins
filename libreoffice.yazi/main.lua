local M = {}

local function cmd_exists(cmd)
    local ok, res = pcall(function()
        return io.popen(cmd):read("*a")
    end)

    return ok and res ~= ""
end

local function lookup_prefix()
    return (ya.target_family() == "windows" and "where" or "command -v") .. " "
end

local function first_existing(candidates)
    local prefix = lookup_prefix()
    for _, c in ipairs(candidates) do
        if c and cmd_exists(prefix .. c) then
            return c
        end
    end
    return ""
end

-- Pure-Rust renderer (https://github.com/clark-labs-inc/libreoffice-rs):
-- `cargo install libreoffice-pure`.  Fast (milliseconds) and has no big install.
local function pure_cmd_path()
    local home = os.getenv("HOME") or os.getenv("USERPROFILE") or ""
    local sep = ya.target_family() == "windows" and "\\" or "/"
    local ext = ya.target_family() == "windows" and ".exe" or ""
    local cargo_bin = home .. sep .. ".cargo" .. sep .. "bin" .. sep

    return first_existing {
        "libreoffice-pure",
        "libreoffice-rs",
        cargo_bin .. "libreoffice-pure" .. ext,
        cargo_bin .. "libreoffice-rs" .. ext,
    }
end

-- Full LibreOffice, used only as a fallback.
local function office_cmd_path()
    local os_name = ya.target_os()
    local candidates = { "libreoffice", "soffice" }

    if os_name == "macos" then
        candidates[#candidates + 1] = "/Applications/LibreOffice.app/Contents/MacOS/soffice"
    elseif os_name == "linux" then
        candidates[#candidates + 1] = "/usr/bin/libreoffice"
    elseif os_name == "windows" then
        candidates[#candidates + 1] = "C:\\Program Files\\LibreOffice\\program\\soffice.exe"
        candidates[#candidates + 1] = (os.getenv("USERPROFILE") or "")
            .. "\\scoop\\apps\\libreoffice\\current\\program\\soffice.exe"
    end

    return first_existing(candidates)
end

-- Resolve once per yazi session; spawning a shell on every peek is wasteful.
local renderer, pdftoppm

local function get_renderer()
    if renderer == nil then
        local pure = pure_cmd_path()
        if pure ~= "" then
            renderer = { kind = "pure", cmd = pure }
        else
            local office = office_cmd_path()
            renderer = office ~= "" and { kind = "office", cmd = office } or false
        end
    end
    return renderer
end

local function get_pdftoppm()
    if pdftoppm == nil then
        pdftoppm = first_existing { "pdftoppm" }
    end
    return pdftoppm
end

local function base_dir(path)
    return string.match(path, "^(.*[/\\])")
end

local function file_basename(path)
    return string.match(path, "([^/\\]+)%.")
end

function M:peek(job)
    if not get_renderer() or get_pdftoppm() == "" then
        return
    end

    local start, cache = os.clock(), ya.file_cache(job)
    if not cache then
        return
    end

    local ok, err = self:preload(job)
    if not ok then
        -- Page out of range (e.g. seeking past the last slide): step back.
        if job.skip > 0 then
            ya.emit("peek", { math.max(0, job.skip - 1), only_if = job.file.url, upper_bound = true })
        end
        return
    end
    if err then
        return
    end

    ya.sleep(math.max(0, rt.preview.image_delay / 1000 + start - os.clock()))

    local _, err = ya.image_show(cache, job.area)
    -- `ui.Text.WRAP` was renamed to `ui.Wrap.YES` in newer Yazi versions.
    local wrap = (ui.Wrap and ui.Wrap.YES) or ui.Text.WRAP
    ya.preview_widget(job, err and ui.Text(tostring(err)):area(job.area):wrap(wrap))
end

function M:seek(job)
    local h = cx.active.current.hovered
    if h and h.url == job.file.url then
        local step = ya.clamp(-1, job.units, 1)
        ya.emit("peek", { math.max(0, cx.active.preview.skip + step), only_if = job.file.url })
    end
end

-- Convert the document to a PDF at `pdf`.  Returns true or (false, Err).
local function to_pdf(r, input, pdf, cache)
    if r.kind == "pure" then
        local output, err = Command(r.cmd)
            :arg { "convert", "--to", "pdf", input, pdf }
            :stdout(Command.PIPED)
            :stderr(Command.PIPED)
            :output()

        if not output then
            return false, Err("Failed to start `%s`, error: %s", r.cmd, err)
        elseif not output.status.success then
            return false, Err("Failed to convert office document to PDF, stderr: %s", output.stderr)
        end
        return true
    end

    -- Full LibreOffice: it cannot choose the output file name, so convert into
    -- the cache directory and rename.
    local outdir = base_dir(tostring(cache))
    local output, err = Command(r.cmd)
        :arg { "--headless", "--convert-to", "pdf", input, "--outdir", outdir }
        :stdout(Command.PIPED)
        :stderr(Command.PIPED)
        :output()

    if not output then
        return false, Err("Failed to start `%s`, error: %s", r.cmd, err)
    elseif not output.status.success then
        return false, Err("Failed to convert office document to PDF, stderr: %s", output.stderr)
    end

    local source = outdir .. file_basename(input) .. ".pdf"
    local ok, rerr = os.rename(source, pdf)
    if not ok then
        return false, Err("Failed to rename `%s` to `%s`, error: %s", source, pdf, rerr)
    end
    return true
end

function M:preload(job)
    local r, pdftoppm_cmd = get_renderer(), get_pdftoppm()
    local cache = ya.file_cache(job)
    if not cache or fs.cha(cache) or not r or pdftoppm_cmd == "" then
        return true
    end

    local input = tostring(job.file.url)
    local pdf = tostring(cache) .. ".pdf"

    -- The PDF is rendered once per file/page cache entry; the pure-Rust
    -- renderer takes milliseconds, so re-rendering per page is cheap.
    if not fs.cha(Url(pdf)) then
        local ok, err = to_pdf(r, input, pdf, cache)
        if not ok then
            return true, err
        end
    end

    local page = tostring(job.skip + 1)
    local output, err = Command(pdftoppm_cmd)
        :arg {
            "-f", page, "-l", page,
            "-jpeg", "-jpegopt", "quality=85",
            "-singlefile", "-r", "150",
            pdf, tostring(cache),
        }
        :stdout(Command.PIPED)
        :stderr(Command.PIPED)
        :output()

    if not output then
        return true, Err("Failed to start `pdftoppm`, error: %s", err)
    elseif not output.status.success then
        if output.status.code == 99 then
            return false, Err("Page %s is out of range", page)
        end
        return true, Err("Failed to render PDF page, stderr: %s", output.stderr)
    end

    -- `pdftoppm -singlefile` wrote `<cache>.jpg`; let Yazi generate the
    -- screen-sized cache from it so `peek()` never decodes the full image.
    return ya.image_precache(Url(tostring(cache) .. ".jpg"), cache)
end

return M
