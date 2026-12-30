# 启动动物工友会（测试模式）。
#   tools\start.ps1            真实模式（用你的 Claude、Codex 订阅）
#   tools\start.ps1 -Mock      模拟模式（不花额度）
#   tools\start.ps1 -Fresh     从头开一家新公司：原来的测试公司整个改名留着（play-旧-日期时间），不删
#   tools\start.ps1 -Old       回到以前那家（backend\state.json，开发时一直用的名册）
# 测试公司放在 play\ 里：第一次是默认户型（一间大办公室加老板办公室），以后接着上次的安排。
param([switch]$Mock, [switch]$Fresh, [switch]$Old)
$root = Split-Path $PSScriptRoot -Parent
$godot = if ($env:GODOT) { $env:GODOT } else { 'E:\Godot\Godot_v4.7.2-stable_win64.exe' }      # 别的电脑：先设 GODOT 环境变量指向 Godot 4.7
$play = Join-Path $root 'play'
if ($Fresh -and -not $Old -and (Test-Path $play)) {
  $keep = "play-旧-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
  Rename-Item $play $keep
  Write-Host "原来的测试公司留在 $keep，这次从头开始。"
}
if ($Old) { Remove-Item Env:OFFICE_HOME -ErrorAction SilentlyContinue }
else { New-Item -ItemType Directory -Force $play | Out-Null; $env:OFFICE_HOME = $play }
$env:OFFICE_KEY = [guid]::NewGuid().ToString('N')      # 界面钥匙：只有这次启动的游戏能发号施令、批准请示
$trust = Join-Path $play 'phone_trust.txt'      # 手机遥控不用钥匙的设备（Tailscale 地址，一行一个）；只在这个开发版里，这台电脑自己的地址不算
if (Test-Path $trust) { $env:OFFICE_PHONE_TRUST = (Get-Content $trust | Where-Object { $_.Trim() }) -join ',' }
# 手机遥控的 https 和新消息提醒（2026-12-29，只在这个开发版里）：用 Tailscale 给这台电脑发的证书，每次启动续一下（90 天有效），
# 放在 play\https\，不进包、不进开源。Tailscale 后台的 HTTPS 还没打开时拿不到：后台照旧用 http，日志里会说一句
$ts = Join-Path $env:ProgramFiles 'Tailscale\tailscale.exe'
if (-not $Old -and (Test-Path $ts)) {
  try {
    $st = & $ts status --json | Out-String | ConvertFrom-Json; $dns = "$($st.Self.DNSName)".TrimEnd('.')
    if ($dns -and -not ($st.CertDomains -contains $dns)) { Write-Host '手机遥控：Tailscale 后台的 HTTPS 还没打开，先用 http，没有新消息提醒。'; $dns = '' }      # 没打开时 tailscale cert 会一直等，不去问
    if ($dns) {
      $certDir = Join-Path $play 'https'; New-Item -ItemType Directory -Force $certDir | Out-Null
      $crt = Join-Path $certDir 'phone.crt'; $pem = Join-Path $certDir 'phone.key'
      $p = Start-Process $ts -ArgumentList 'cert', '--cert-file', "`"$crt`"", '--key-file', "`"$pem`"", $dns -WindowStyle Hidden -PassThru
      if (-not $p.WaitForExit(90000)) { $p.Kill() }      # 第一次发证书要几十秒；以后续期是现成的，一下就好
      $env:OFFICE_PHONE_CERT = $crt; $env:OFFICE_PHONE_CERT_KEY = $pem
      if (-not (Test-Path $crt)) { Write-Host '手机遥控：还没拿到 Tailscale 的 HTTPS 证书（Tailscale 后台的 HTTPS 打开了吗？），先用 http，没有新消息提醒。' }
    }
  } catch { Write-Host "手机遥控：问 Tailscale 要证书时出错（$($_.Exception.Message)），先用 http。" }
}
$env:OFFICE_RELOAD = '1'                                 # 设置里有“重新载入（测试用）”
$env:OFFICE_STARTED = [DateTimeOffset]::Now.ToUnixTimeMilliseconds()      # 这个脚本自己改过的话，重新载入换不了它，要整个重开
$nodeArgs = @('server.js'); if ($Mock) { $nodeArgs += '--mock' }
$backend = Start-Process node -ArgumentList $nodeArgs -WorkingDirectory "$root\backend" -WindowStyle Hidden -PassThru
try {
  # 重新载入：游戏以 42 退出是只换画面（后台和员工照常）；43 是后台也在换，等它收好退出再一起开
  do {
    if ($backend.HasExited) { $backend = Start-Process node -ArgumentList $nodeArgs -WorkingDirectory "$root\backend" -WindowStyle Hidden -PassThru }
    $game = Start-Process $godot -ArgumentList '--path', "`"$root\game`"" -Wait -PassThru
    $code = $game.ExitCode
    if ($code -eq 43) { Write-Host '重新载入：等后台收好……'; $backend.WaitForExit(180000) | Out-Null }
    elseif ($code -eq 42) { Write-Host '重新载入画面……' }
    if ($code -eq 42 -or $code -eq 43) {
      # 新加的模型、图片、带 class_name 的脚本要先导入一次，新窗口才认得。走测试用的壳项目，不往你的日志文件夹里写
      $shell = Join-Path $root '.test_shell'; $where = if (Test-Path (Join-Path $shell 'assets')) { $shell } else { "$root\game" }
      if ($where -eq $shell) { Copy-Item "$root\game\project.godot" (Join-Path $shell 'project.godot') -Force }
      Start-Process $godot -ArgumentList '--headless', '--import', '--path', "`"$where`"" -WindowStyle Hidden -Wait | Out-Null
    }
  } while ($code -eq 42 -or $code -eq 43)
}
finally {
  if (-not $backend.HasExited) { Write-Host '正在收尾：把新说的话接回原来的对话，请稍等……'; node "$root\backend\bye.js"; $backend.WaitForExit(2000) | Out-Null }
  # /T：连同正在干活的员工进程一起关
  if (-not $backend.HasExited) { taskkill /T /F /PID $backend.Id | Out-Null }
}
