# AGENTS.md

本文件为在此仓库中工作的编码助手提供指导。

## 构建命令

全部通过 `just` 管理：

```sh
just all                  # 下载字体 + 编译 src/*.typ
just fonts                # 仅下载字体(--no-link 切换本地模式)
just compile              # 编译 src/*.typ(-e FILE 按文件名跳过)
just build FILE           # 编译单个 .typ 文件
just watch FILE           # 监视模式实时预览
just clean                # 清理 build/ (--fonts 同时清 ./fonts)
```

flags 可组合转发：`just all --no-link -e example.typ`

## 项目架构

Typst 模板项目，文档入口放在 `src/`，共享库放在 `lib/`。

- **`lib/lib.typ`** — 共享库入口，目前为占位文件。
- **`src/example.typ`** — 示例入口，通过 `#import "/lib/lib.typ": *` 导入共享库。

### 字体

通过 `just fonts` 下载思源宋体/黑体。默认软链接模式：字体实际在 `~/.local/data/fonts/`，`./fonts` 是指向它的软链接（跨项目共享、仅下载缺失字族）。`--no-link` 切回本地 `./fonts`。

Typst 编译通过 `--root .` 指定项目根目录，通过 `--font-path fonts` 加载字体。

### build/

编译输出目录，被 `.gitignore` 排除。
