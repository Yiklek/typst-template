# ──────────────────────────────────────────────
# Typst 项目构建 — 思源字体 + 编译
# 支持 bash (Unix/macOS) 与 PowerShell (Windows)
# ──────────────────────────────────────────────
# just [FLAGS]                  → 下载字体并编译,FLAGS 转发给 fonts 和 compile
# just fonts [FLAGS]            → 下载思源宋体/黑体(软链接到共享目录,默认)
# just fonts --no-link          → 非软链接:直接下到本地 ./fonts
# just compile [FLAGS]          → 编译所有 .typ
# just compile -e FILE [...]    → 跳过指定文件(可多个,-e f1 f2 -e f3)
# just build FILE                 → 编译单个文件
# just watch FILE                 → 监视模式实时预览
# just clean                   → 清理 PDF(build/)
# just clean --fonts           → 清理 PDF + ./fonts(软链接模式下仅删链接)
# ──────────────────────────────────────────────
# 软链接模式(默认):字体存放于 $HOME/.local/data/fonts,
#   当前目录 ./fonts 为指向它的软链接,跨项目共享、仅下载缺失字族。
#   --no-link:字体直接下载到项目本地 ./fonts。
# Windows 不支持软链接模式,始终下载到本地 ./fonts。
#
# 注意:若 ./fonts 已是真实目录,默认软链接模式会报错。
#   继续用本地:just fonts --no-link
#   切到共享:  mv fonts/*.otf ~/.local/data/fonts/ && rmdir fonts  后  just fonts
# ──────────────────────────────────────────────

set windows-shell := ["powershell.exe", "-NoLogo", "-Command"]

font_dir        := "fonts"
shared_font_dir := home_directory() / ".local" / "data" / "fonts"
build_dir       := "build"
sans_version    := "2.005R"
serif_version   := "2.003R"
sans_url        := "https://github.com/adobe-fonts/source-han-sans/releases/download/" + sans_version + "/09_SourceHanSansSC.zip"
serif_url       := "https://github.com/adobe-fonts/source-han-serif/releases/download/" + serif_version + "/09_SourceHanSerifSC.zip"

# ── 帮助(默认目标) ──────────────────────────
help:
    @echo "just — Typst 项目构建"
    @echo ""
    @echo "Usage:"
    @echo "  just                        默认:下载字体 + 编译全部"
    @echo "  just install-typst          从 GitHub Release 安装最新版 Typst"
    @echo "  just fonts [FLAGS]          下载思源字体"
    @echo "    --no-link                   非软链接,直接下到本地 ./fonts"
    @echo "  just compile [FLAGS]        编译所有 .typ"
    @echo "    -e FILE [...]              跳过指定文件(可多个,-e f1 f2 -e f3)"
    @echo "  just build FILE             编译单个文件"
    @echo "  just watch FILE             监视模式实时预览"
    @echo "  just clean                  清理 PDF(build/)"
    @echo "    --fonts                     同时清理 ./fonts"
    @echo ""
    @echo "Flags 可组合转发,e.g. just all --no-link -e example.typ"

# 从 Typst 官方 GitHub Release 安装最新版
typst_release := "https://github.com/typst/typst/releases/latest/download"

[unix]
install-typst:
    #!/bin/sh
    set -eu
    case "$(uname -s)-$(uname -m)" in
        Darwin-arm64) target=aarch64-apple-darwin ;;
        Darwin-x86_64) target=x86_64-apple-darwin ;;
        Linux-x86_64) target=x86_64-unknown-linux-musl ;;
        Linux-aarch64|Linux-arm64) target=aarch64-unknown-linux-musl ;;
        Linux-armv7l) target=armv7-unknown-linux-musleabi ;;
        Linux-riscv64) target=riscv64gc-unknown-linux-gnu ;;
        *) echo "不支持的平台：$(uname -sm)" >&2; exit 1 ;;
    esac
    tmp=$(mktemp -d)
    trap 'rm -rf -- "$tmp"' EXIT
    curl -fsSL "{{typst_release}}/typst-$target.tar.xz" -o "$tmp/typst.tar.xz"
    tar -xJf "$tmp/typst.tar.xz" -C "$tmp" "typst-$target/typst"
    bin="$HOME/.local/bin"
    mkdir -p "$bin"
    install -m 755 "$tmp/typst-$target/typst" "$bin/typst"
    "$bin/typst" --version
    if [ "$(command -v typst || :)" != "$bin/typst" ]; then echo "请将 $bin 放到 PATH 首位"; fi

[windows]
install-typst:
    @$ErrorActionPreference = 'Stop'; \
    $arch = switch ([Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString()) { 'X64' { 'x86_64' } 'Arm64' { 'aarch64' } default { throw 'Unsupported architecture' } }; \
    $name = "typst-$arch-pc-windows-msvc"; \
    $bin = Join-Path $(if ($env:HOME) { $env:HOME } else { $HOME }) '.cargo\bin'; \
    $tmp = New-Item -ItemType Directory -Path (Join-Path $env:TEMP ([guid]::NewGuid().ToString())); \
    try { \
        Invoke-WebRequest -UseBasicParsing -Uri "{{typst_release}}/$name.zip" -OutFile "$tmp/typst.zip"; \
        Expand-Archive -LiteralPath "$tmp/typst.zip" -DestinationPath $tmp.FullName; \
        New-Item -ItemType Directory -Force -Path $bin | Out-Null; \
        Copy-Item -LiteralPath "$tmp/$name/typst.exe" -Destination $bin -Force; \
        & "$bin/typst.exe" --version; \
        if ($LASTEXITCODE -ne 0) { throw 'Typst verification failed' }; \
        Write-Host "请确保 $bin 位于 PATH 首位"; \
    } finally { Remove-Item -LiteralPath $tmp.FullName -Recurse -Force }

# ── 构建全部(FLAGS 全量转发给 fonts 和 compile) ─
[unix]
all *args='':
    just fonts {{args}}
    just compile {{args}}

[windows]
all *args='':
    just fonts {{args}}
    just compile {{args}}

# ── 字体下载(自包含:参数解析 + 软链接准备 + 下载) ─
[unix]
fonts *args='':
    @symlink="true"; \
    if [ -n "{{args}}" ]; then \
        for a in {{args}}; do \
            case "$a" in --no-link) symlink="false";; --link|-l) symlink="true";; esac; \
        done; \
    fi; \
    if [ "$symlink" = "true" ]; then \
        mkdir -p "{{shared_font_dir}}"; \
        if [ -e fonts ] && [ ! -L fonts ]; then \
            echo "✗ ./fonts 是真实目录,无法创建软链接。请手动移动或删除 ./fonts 后重试,或使用 'just fonts --no-link'。"; \
            exit 1; \
        fi; \
        [ -e fonts ] || ln -s "{{shared_font_dir}}" fonts; \
    else \
        mkdir -p fonts; \
    fi; \
    if [ -f "{{font_dir}}/SourceHanSansSC-Regular.otf" ]; then \
        echo "✓ Source Han Sans SC 已存在,跳过"; \
    else \
        echo "⬇  Downloading Source Han Sans SC (思源黑体)..."; \
        curl -fSL -o /tmp/source-han-sans.zip "{{sans_url}}"; \
        unzip -qo /tmp/source-han-sans.zip -d /tmp/source-han-sans; \
        cp /tmp/source-han-sans/OTF/SimplifiedChinese/*.otf "{{font_dir}}/"; \
        rm -rf /tmp/source-han-sans /tmp/source-han-sans.zip; \
        echo "✓ Source Han Sans SC installed"; \
    fi; \
    if [ -f "{{font_dir}}/SourceHanSerifSC-Regular.otf" ]; then \
        echo "✓ Source Han Serif SC 已存在,跳过"; \
    else \
        echo "⬇  Downloading Source Han Serif SC (思源宋体)..."; \
        curl -fSL -o /tmp/source-han-serif.zip "{{serif_url}}"; \
        unzip -qo /tmp/source-han-serif.zip -d /tmp/source-han-serif; \
        cp /tmp/source-han-serif/OTF/SimplifiedChinese/*.otf "{{font_dir}}/"; \
        rm -rf /tmp/source-han-serif /tmp/source-han-serif.zip; \
        echo "✓ Source Han Serif SC installed"; \
    fi

# Windows 不支持软链接模式,始终本地 ./fonts
[windows]
fonts *args='':
    @echo "⬇  Downloading fonts (local mode)..."
    New-Item -ItemType Directory -Force -Path fonts | Out-Null
    if (Test-Path "{{font_dir}}\SourceHanSansSC-Regular.otf") {
        Write-Host "✓ Source Han Sans SC 已存在,跳过"
    } else {
        Write-Host "⬇  Downloading Source Han Sans SC (思源黑体)..."
        $tmp = "$env:TEMP\source-han-sans"
        Invoke-WebRequest -Uri "{{sans_url}}" -OutFile "$tmp.zip"
        Expand-Archive -Path "$tmp.zip" -DestinationPath $tmp -Force
        Copy-Item -Path "$tmp\OTF\SimplifiedChinese\*.otf" -Destination "{{font_dir}}\"
        Remove-Item -Recurse -Force $tmp, "$tmp.zip"
        Write-Host "✓ Source Han Sans SC installed"
    }
    if (Test-Path "{{font_dir}}\SourceHanSerifSC-Regular.otf") {
        Write-Host "✓ Source Han Serif SC 已存在,跳过"
    } else {
        Write-Host "⬇  Downloading Source Han Serif SC (思源宋体)..."
        $tmp = "$env:TEMP\source-han-serif"
        Invoke-WebRequest -Uri "{{serif_url}}" -OutFile "$tmp.zip"
        Expand-Archive -Path "$tmp.zip" -DestinationPath $tmp -Force
        Copy-Item -Path "$tmp\OTF\SimplifiedChinese\*.otf" -Destination "{{font_dir}}\"
        Remove-Item -Recurse -Force $tmp, "$tmp.zip"
        Write-Host "✓ Source Han Serif SC installed"
    }

# ── 编译所有 .typ 文件 ────────────────────────
# --exclude FILE 或 -e FILE 跳过指定文件(可多个,-e f1 f2 -e f3)
[unix]
compile *args='':
    @echo "🔨 Compiling all .typ files..."
    mkdir -p {{build_dir}}
    @excludes=""; in_excl=0; \
    if [ -n "{{args}}" ]; then \
        for a in {{args}}; do \
            case "$a" in \
                --exclude|-e) in_excl=1 ;; \
                *) if [ "$in_excl" = 1 ]; then excludes="$excludes $a"; else in_excl=0; fi ;; \
            esac; \
        done; \
    fi; \
    for f in src/*.typ; do \
        skip=0; \
        for e in $excludes; do \
            [ "${f#src/}" = "$e" ] && { skip=1; break; }; \
        done; \
        [ "$skip" = 1 ] && { echo "  ⊘ $f (excluded)"; continue; }; \
        echo "  → $f"; \
        name=${f##*/}; \
        typst compile --root . --font-path {{font_dir}} "$f" "{{build_dir}}/${name%.typ}.pdf"; \
    done
    @echo "✓ Done → {{build_dir}}/"

[windows]
compile *args='':
    @echo "🔨 Compiling all .typ files..."
    New-Item -ItemType Directory -Force -Path "{{build_dir}}" | Out-Null
    $excludes = @(); $inExcl = $false; \
    $flags = "{{args}}"; \
    if ($flags) { foreach ($a in (-split $flags)) { switch ($a) { '--exclude' { $inExcl = $true } '-e' { $inExcl = $true } default { if ($inExcl) { $excludes += $a } else { $inExcl = $false } } } } }; \
    Get-ChildItem src/*.typ -File | ForEach-Object { \
        if ($excludes -contains $_.Name) { Write-Host "  ⊘ $($_.Name) (excluded)"; return }; \
        Write-Host "  → $($_.Name)"; \
        typst compile --root . --font-path {{font_dir}} $_.FullName "{{build_dir}}\$($_.BaseName).pdf" \
    }
    @echo "✓ Done → {{build_dir}}\"

# ── 编译单个文件 (跨平台,无 shell 差异) ──────
build FILE:
    @echo "🔨 Compiling {{FILE}}..."
    typst compile --root . --font-path {{font_dir}} "{{FILE}}" "{{build_dir}}/{{file_stem(FILE)}}.pdf"

# ── 监视模式 (跨平台) ─────────────────────────
watch FILE:
    typst watch --root . --font-path {{font_dir}} "{{FILE}}" "{{build_dir}}/{{file_stem(FILE)}}.pdf"

# ── 清理(默认只清 build/,加 --fonts 同时清 ./fonts) ─
# 软链接模式下:--fonts 仅删除 ./fonts 软链接,不影响共享目录。
[unix]
clean *args='':
    @rm_fonts=0; \
    for a in {{args}}; do case "$a" in --fonts) rm_fonts=1 ;; esac; done; \
    rm -rf {{build_dir}}; \
    [ "$rm_fonts" = 1 ] && rm -rf {{font_dir}}; \
    echo "✓ Cleaned"

[windows]
clean *args='':
    $rmFonts = $false; \
    $flags = "{{args}}"; \
    if ($flags) { foreach ($a in (-split $flags)) { if ($a -eq '--fonts') { $rmFonts = $true } } }; \
    Remove-Item -Recurse -Force {{build_dir}} -ErrorAction SilentlyContinue; \
    if ($rmFonts) { Remove-Item -Recurse -Force {{font_dir}} -ErrorAction SilentlyContinue }; \
    Write-Host "✓ Cleaned"
