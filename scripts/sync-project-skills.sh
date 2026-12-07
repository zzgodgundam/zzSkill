#!/usr/bin/env bash
# 在專案內的 skill 目錄建立指向所有 skill 的相對 symlink，
# 讓在此 repo 中開啟的 AI agent 自動載入整個 skill set：
#   .claude/skills  → Claude Code（本機或雲端）
#   .agents/skills  → OpenAI Codex、Google Antigravity
# 新增/移除 skill 或更新 submodule 後請重新執行。
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

skill_mds="$(find skills external -name SKILL.md -not -path '*/.git/*' | sort)"

for dest in .claude/skills .agents/skills; do
  mkdir -p "$dest"
  # 清除舊的 symlink（只刪 symlink，不動實體資料夾）
  find "$dest" -maxdepth 1 -type l -delete

  count=0
  while IFS= read -r skill_md; do
    [[ -n "$skill_md" ]] || continue
    dir="$(dirname "$skill_md")"
    name="$(basename "$dir")"
    if [[ -e "$dest/$name" ]]; then
      echo "略過重複名稱: $name ($dir)"
      continue
    fi
    ln -s "../../$dir" "$dest/$name"
    count=$((count + 1))
  done <<<"$skill_mds"
  echo "已在 $dest 連結 $count 個 skill"
done
