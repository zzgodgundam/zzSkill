#!/usr/bin/env bash
# 將本 repo 中的所有 skill 以 symlink 方式安裝到 AI agent 的全域 skills 目錄
# 用法:
#   scripts/install.sh                            # 安裝到所有支援的 agent
#   scripts/install.sh --agent codex [--agent …]  # 只安裝到指定的 agent（可重複）
#   scripts/install.sh <目標目錄>                  # 安裝到指定目錄
# 支援的 agent 與目錄:
#   claude      → ~/.claude/skills          (Claude Code)
#   codex       → ~/.agents/skills          (OpenAI Codex)
#   antigravity → ~/.gemini/config/skills   (Google Antigravity)
# 會掃描 skills/ 與 external/ 下所有含 SKILL.md 的資料夾，
# 並清除目標目錄中指向本 repo、但已不再是 skill 的無效連結（不會動到其他來源的 skill）
# 目標目錄中已存在的同名項目若不是指向本 repo（實體資料夾或其他 repo 的連結），會略過不覆蓋
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
root="$(pwd)"

agent_dir() {
  case "$1" in
    claude) echo "$HOME/.claude/skills" ;;
    codex) echo "$HOME/.agents/skills" ;;
    antigravity) echo "$HOME/.gemini/config/skills" ;;
    *) echo "未知的 agent: $1（可用: claude、codex、antigravity、all）" >&2; return 1 ;;
  esac
}

targets=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --agent)
      [[ -n "${2:-}" ]] || { echo "--agent 需要指定名稱" >&2; exit 1; }
      if [[ "$2" == all ]]; then
        for a in claude codex antigravity; do targets+=("$(agent_dir "$a")"); done
      else
        d="$(agent_dir "$2")" || exit 1
        targets+=("$d")
      fi
      shift 2 ;;
    -h|--help) sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) targets+=("$1"); shift ;;
  esac
done
if [[ ${#targets[@]} -eq 0 ]]; then
  for a in claude codex antigravity; do targets+=("$(agent_dir "$a")"); done
fi

git submodule update --init --recursive
skill_mds="$(find skills external -name SKILL.md -not -path '*/.git/*' | sort)"

install_to() {
  local target="$1" current="" count=0 removed=0 skill_md dir name link existing dest
  mkdir -p "$target"
  while IFS= read -r skill_md; do
    [[ -n "$skill_md" ]] || continue
    dir="$(dirname "$skill_md")"
    name="$(basename "$dir")"
    link="$target/$name"
    if [[ -e "$link" && ! -L "$link" ]]; then
      echo "略過 $name：$link 已存在且不是 symlink"
      continue
    fi
    if [[ -L "$link" ]]; then
      existing="$(readlink "$link")"
      if [[ "$existing" != "$root/"* ]]; then
        echo "略過 $name：$link 已連結到其他來源（$existing）"
        continue
      fi
    fi
    ln -sfn "$root/$dir" "$link"
    current+="$root/$dir"$'\n'
    echo "已連結 $name -> $dir"
    count=$((count + 1))
  done <<<"$skill_mds"

  # 清除無效連結：指向本 repo 但目標已不存在或不再是 skill
  while IFS= read -r link; do
    dest="$(readlink "$link")"
    [[ "$dest" == "$root/"* ]] || continue
    if ! grep -Fxq -- "$dest" <<<"$current"; then
      rm -f "$link"
      echo "已移除無效連結 $(basename "$link") -> ${dest#$root/}"
      removed=$((removed + 1))
    fi
  done < <(find "$target" -mindepth 1 -maxdepth 1 -type l)

  echo "完成，共安裝 $count 個 skill 到 $target（移除 $removed 個無效連結）"
}

for t in "${targets[@]}"; do
  install_to "$t"
done
