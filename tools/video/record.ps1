# Studio oyun alanını kaydeder (rehber §8 video tarifi). Studio'yu öne alır, ffmpeg gdigrab ile çeker.
#   powershell -File tools/video/record.ps1 -Seconds 30 -Out assets/store/video/raw.mp4
#   -Frames 1 -Out x.png : tek kare (ölçüm için)
# Ekran 1920x1080 fiziksel; Studio tam ekran (büyütülmüş) olmalı. Bölge: oyun alanının 16:9 ortası.
param(
	[int]$Seconds = 30,
	[int]$Frames = 0,
	[string]$Out = "assets/store/video/raw.mp4",
	[int]$X = 200, [int]$Y = 260, [int]$W = 1194, [int]$H = 672,
	[switch]$Full
)
$ff = Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Recurse -Filter ffmpeg.exe -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
$sig = '[DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h); [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);'
$t = Add-Type -MemberDefinition $sig -Name RecWin -Namespace RecWin -PassThru
$p = Get-Process RobloxStudioBeta | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
$t::ShowWindow($p.MainWindowHandle, 6) | Out-Null
Start-Sleep -Milliseconds 300
$t::ShowWindow($p.MainWindowHandle, 3) | Out-Null
$t::SetForegroundWindow($p.MainWindowHandle) | Out-Null
Start-Sleep -Milliseconds 700
$region = if ($Full) { @() } else { @("-offset_x", $X, "-offset_y", $Y, "-video_size", "${W}x${H}") }
if ($Frames -gt 0) {
	& $ff -y -loglevel error -f gdigrab -draw_mouse 0 @region -i desktop -frames:v $Frames $Out
} else {
	& $ff -y -loglevel error -f gdigrab -draw_mouse 0 -framerate 30 @region -i desktop -t $Seconds -c:v libx264 -preset veryfast -crf 18 -pix_fmt yuv420p $Out
}
"done $Out"
