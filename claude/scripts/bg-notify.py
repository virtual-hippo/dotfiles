#!/usr/bin/env python3
"""Claude Code の Notification hook。裏で動くセッション（`claude --bg -w` で起動したもの）が
止まったら、Windows のトースト通知を出す。WSL から使う。

- 対象は cwd が `.claude/worktrees/` の下にあるセッションだけ。手元で開いているセッションでは何もしない。
- 許可待ちと質問は、閉じるまで右下に残るリマインダー扱いで出す（応答不可（集中モード）の間も出る）。
  完了はふつうの通知（応答不可の間は通知センターに入るだけ）。
- 入力待ちのときは、最後の返事の最終行を見て「完了」か「質問」かを見分ける。
  最終行が `完了: 〇〇` / `質問: 〇〇` なら、その中身を通知に出す。ないときは「止まっています」と出す。
- 失敗しても終了コード 0 で返し、セッションを止めない。

使い方:
  hook:  python3 bg-notify.py [--app-id ID] [--app-name 名前] [--name-prefix 接頭辞]
         --name-prefix: セッション名の頭から落とす文字列（例: "desk: "）。差出人名と重なるため
  初回:  python3 bg-notify.py --setup [--app-id ID] [--app-name 名前] [--emoji 絵文字]
         アイコンを %LOCALAPPDATA%\\<ID>\\icon.png に描き、通知の差出人名とアイコンを HKCU に登録する（管理者権限は不要）。
         登録しなければ、差出人は Windows PowerShell になる。
"""
import argparse
import base64
import json
import re
import subprocess
import sys

MARK = re.compile(r"^\s*(完了|質問)\s*[:：]\s*(.+)$")

# 環境変数は PowerShell に渡らないので、文字列は base64 にして埋め込む。スクリプトは -EncodedCommand で渡す
PS_DECODE = "function D($s) { [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($s)) }\n"

PS_TOAST = PS_DECODE + r"""
function X($s) { [Security.SecurityElement]::Escape((D $s)) }
[Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] > $null
[Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime] > $null
$body = @"
<visual><binding template="ToastGeneric">
<text>$(X '{title}')</text><text>$(X '{line1}')</text><text>$(X '{line2}')</text>
<text placement="attribution">$(X '{attribution}')</text>
</binding></visual>
"@
# リマインダーは閉じるボタンがないと残らない
if ((D '{urgent}') -eq '1') {
  $xml = '<toast scenario="reminder">' + $body + '<actions><action content="閉じる" arguments="dismiss" activationType="system"/></actions><audio src="ms-winsoundevent:Notification.Reminder"/></toast>'
} else {
  $xml = '<toast>' + $body + '</toast>'
}
$doc = New-Object Windows.Data.Xml.Dom.XmlDocument
$doc.LoadXml($xml)
$app = D '{app}'
if (-not (Test-Path "HKCU:\Software\Classes\AppUserModelId\$app")) { $app = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe' }
[Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($app).Show([Windows.UI.Notifications.ToastNotification]::new($doc))
"""

# 紺の角丸に絵文字の白い線画を描く（WPF では絵文字がカラーにならない）
PS_SETUP = PS_DECODE + r"""
Add-Type -AssemblyName PresentationCore, PresentationFramework, WindowsBase
$app = D '{app}'
$dir = "$env:LOCALAPPDATA\$app"; New-Item -ItemType Directory -Force $dir > $null
$size = 256
$dv = New-Object System.Windows.Media.DrawingVisual
$dc = $dv.RenderOpen()
$bg = New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.Color]::FromRgb(0x2B,0x3A,0x55))
$dc.DrawRoundedRectangle($bg, $null, (New-Object System.Windows.Rect 0,0,$size,$size), 48, 48)
$tf = New-Object System.Windows.Media.Typeface 'Segoe UI Emoji'
$ft = New-Object System.Windows.Media.FormattedText (D '{emoji}'), ([Globalization.CultureInfo]::InvariantCulture), ([System.Windows.FlowDirection]::LeftToRight), $tf, 150, ([System.Windows.Media.Brushes]::White), 1.0
$b = $ft.BuildGeometry((New-Object System.Windows.Point 0,0)).Bounds
$dc.DrawText($ft, (New-Object System.Windows.Point (($size - $b.Width)/2 - $b.X), (($size - $b.Height)/2 - $b.Y)))
$dc.Close()
$bmp = New-Object System.Windows.Media.Imaging.RenderTargetBitmap $size, $size, 96, 96, ([System.Windows.Media.PixelFormats]::Pbgra32)
$bmp.Render($dv)
$enc = New-Object System.Windows.Media.Imaging.PngBitmapEncoder
$enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($bmp))
$fs = [IO.File]::Create("$dir\icon.png"); $enc.Save($fs); $fs.Close()
$key = "HKCU:\Software\Classes\AppUserModelId\$app"
New-Item -Force $key > $null
Set-ItemProperty $key DisplayName (D '{name}')
Set-ItemProperty $key IconUri "$dir\icon.png"
Write-Output "registered $key"
"""


def b64(text: str) -> str:
    return base64.b64encode(text.encode()).decode()


def fill(script: str, **values: str) -> str:
    for k, v in values.items():
        script = script.replace("{" + k + "}", b64(v))
    return script


def run_ps(script: str, wait: bool = False) -> None:
    encoded = base64.b64encode(script.encode("utf-16-le")).decode()
    cmd = ["powershell.exe", "-NoProfile", "-NonInteractive", "-EncodedCommand", encoded]
    if wait:
        subprocess.run(cmd, stdin=subprocess.DEVNULL, timeout=120)
    else:
        subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                         start_new_session=True)


def find_session(session_id: str) -> dict:
    try:
        out = subprocess.run(["claude", "agents", "--json"], capture_output=True, text=True, timeout=20).stdout
        return next((s for s in json.loads(out) if s.get("sessionId") == session_id), {})
    except (subprocess.SubprocessError, OSError, ValueError):
        return {}


def last_mark(transcript: str) -> tuple[str, str] | None:
    """最後の返事の最終行が `完了: 〇〇` / `質問: 〇〇` なら (種類, 中身) を返す。"""
    try:
        with open(transcript, encoding="utf-8") as f:
            rows = [json.loads(line) for line in f if line.strip()]
    except (OSError, ValueError):
        return None
    for row in reversed(rows):
        if row.get("type") != "assistant":
            continue
        texts = [c.get("text", "") for c in row.get("message", {}).get("content", []) if c.get("type") == "text"]
        if not any(t.strip() for t in texts):
            continue
        lines = [l for l in "\n".join(texts).splitlines() if l.strip()]
        m = MARK.match(lines[-1].strip("*_ `")) if lines else None
        return (m.group(1), m.group(2).strip()) if m else None
    return None


def message(data: dict, name: str) -> tuple[str, str, str, bool]:
    """(見出し, 一行目, 二行目, 急ぎか) を返す。急ぎはリマインダー扱いで出す。"""
    req = f"依頼: {name}"
    if data.get("notification_type") == "permission_prompt":
        return "許可待ちで止まっています", req, "許可するか決めると続きます", True
    mark = last_mark(data.get("transcript_path", ""))
    if mark and mark[0] == "完了":
        return "完了しました", mark[1], req, False
    if mark and mark[0] == "質問":
        return "質問があります", mark[1], req, True
    return "止まっています", req, "終わったか、質問で止まっています", True


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--setup", action="store_true")
    ap.add_argument("--app-id", default="ClaudeBackground")
    ap.add_argument("--app-name", default="Claude Code")
    ap.add_argument("--emoji", default="\U0001F99B")
    ap.add_argument("--name-prefix", default="")
    args = ap.parse_args()
    if args.setup:
        run_ps(fill(PS_SETUP, app=args.app_id, name=args.app_name, emoji=args.emoji), wait=True)
        return
    try:
        data = json.load(sys.stdin)
    except ValueError:
        return
    if "/.claude/worktrees/" not in data.get("cwd", ""):
        return
    s = find_session(data.get("session_id", ""))
    name = s.get("name", "").removeprefix(args.name_prefix) or "（名前なし）"
    sid = s.get("id") or data.get("session_id", "")[:8]
    title, line1, line2, urgent = message(data, name)
    try:
        run_ps(fill(PS_TOAST, app=args.app_id, title=title, line1=line1, line2=line2, urgent="1" if urgent else "0",
                    attribution=f"claude attach {sid}"))
    except OSError:
        pass


if __name__ == "__main__":
    main()
