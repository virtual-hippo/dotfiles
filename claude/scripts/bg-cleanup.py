#!/usr/bin/env python3
"""終わった裏のセッション（`claude --bg -w` で `.claude/worktrees/` に起動したもの）のうち、
作業が main に入ったものを `claude rm` で片付ける。SessionStart hook から呼ぶ。

- 消すのは、終わっていて、コミットがあり、そのパッチがすべて origin/main に入り、未コミットの変更がないものだけ。
  コミットのないもの（質問で止まったものなど）や未マージのものは残し、一覧に出す。
- 終わったセッションは `claude agents` の cwd が起動した場所に戻るので、ワークツリーの側から
  セッション履歴のフォルダ（パスの英数字以外を - にした名前）を引いてセッションを見つける。
- origin/main は呼ぶ前に fetch しておく。stdout は Claude のコンテキストに入る。失敗しても終了コード 0 で返す。
"""
import json
import re
import subprocess
from pathlib import Path


def git(*args: str) -> str:
    return subprocess.run(["git", *args], capture_output=True, text=True, timeout=30).stdout.strip()


def cleanup_one(wt: Path, sessions: list[dict], removed: list[str], kept: list[str]) -> None:
    """ワークツリー 1 つについて、対応する裏のセッションを片付けるか決める。"""
    history = Path.home() / ".claude" / "projects" / re.sub(r"[^A-Za-z0-9-]", "-", str(wt))
    s = next((s for s in sessions if (history / f"{s.get('sessionId')}.jsonl").exists()), None)
    if s is None:
        return
    name = s.get("name") or s["id"]
    if s.get("state") != "done" or s.get("status") in ("busy", "waiting"):
        kept.append(f"{name}（{s.get('waitingFor') or s.get('status') or s.get('state')}）")
        return

    def wgit(*args: str) -> str:
        return subprocess.run(["git", "-C", str(wt), *args], capture_output=True, text=True, timeout=30).stdout

    # コミットしていないセッション（質問で止まったものなど）は、残して人が見る
    reflog = wgit("log", "-g", "--format=%gs", "HEAD").splitlines()
    committed = any(l.startswith(("commit", "cherry-pick", "revert")) for l in reflog)
    # 自動マージは main の先頭にリベースして入れるので、ハッシュでなくパッチの一致で見る
    merged = not any(l.startswith("+") for l in wgit("cherry", "origin/main", "HEAD").splitlines())
    if not (committed and merged and not wgit("status", "--porcelain").strip()):
        kept.append(f"{name}（{'main に未マージ、または未コミットの変更あり' if committed else 'コミットなし'}）")
        return
    r = subprocess.run(["claude", "rm", s["id"]], capture_output=True, text=True, timeout=60)
    # リベースで入ったコミットは「どのリモートにもない」と止められる。パッチは main と一致を確かめたので捨ててよい
    if r.returncode != 0 and (m := re.search(r"--discard-unpushed (\S+)", r.stdout + r.stderr)):
        r = subprocess.run(["claude", "rm", s["id"], "--discard-unpushed", m.group(1)],
                           capture_output=True, text=True, timeout=60)
    (removed if r.returncode == 0 else kept).append(name)


def cleanup_bg() -> str:
    try:
        root = Path(git("rev-parse", "--show-toplevel"))
        common = git("rev-parse", "--path-format=absolute", "--git-common-dir")
        worktrees = Path(common).parent / ".claude" / "worktrees"
        if not worktrees.is_dir():
            return ""
        out = subprocess.run(["claude", "agents", "--json", "--all"], capture_output=True, text=True, timeout=30).stdout
        sessions = [s for s in json.loads(out) if s.get("kind") == "background"]
        removed, kept = [], []
        for wt in sorted(p for p in worktrees.iterdir() if p.is_dir() and p != root):
            try:
                cleanup_one(wt, sessions, removed, kept)
            except (subprocess.SubprocessError, OSError, KeyError) as e:
                kept.append(f"{wt.name}（片付けに失敗: {e}）")
        if not removed and not kept:
            return ""
        msg = f"裏のセッション: {len(removed)} 件片付けた"
        return msg + (f"。残っている: {'、'.join(kept)}（`claude agents` で確認）" if kept else "")
    except (subprocess.SubprocessError, OSError, ValueError, KeyError) as e:
        return f"裏のセッションの片付け: 失敗（{e}）"


if __name__ == "__main__":
    if msg := cleanup_bg():
        print(msg)
