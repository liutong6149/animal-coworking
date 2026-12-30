// 远程电脑是 Windows 的时候（2026-12-29）：那边的 OpenSSH 服务的登录 shell 是 PowerShell（或 cmd），没有 sh，所以 far.js 那套 sh 脚本跑不了。
// 这里是同样几件事的 PowerShell 版，只用 Windows 自带的 PowerShell 5.1，不靠 Git Bash：
// - 连过去只跑一条固定的命令：powershell -NoProfile -NonInteractive -EncodedCommand <BOOT>。登录 shell 是 PowerShell（-c）还是 cmd（/c）都一样，
//   里面只有字母数字，不会被哪一层的引号规则弄坏，也不会超过 cmd 一行 8191 个字的上限。
// - BOOT 从标准输入一个字节一个字节地读：先是一行“多少字节”，再是那么多字节的真正脚本（UTF-8），然后运行它。
//   多一个字节都不读，所以后面的输入（Claude Code 的流式 JSON、Codex app-server、ACP、要送过去的文件）原样留给脚本里起的程序。
// - 脚本的输出全走原始的标准输出（不经过 PowerShell 的排版，不换编码、不加 \r），和 sh 版输出一模一样的格式，far.js / places.js 照旧解析。
// - 起程序用 .NET 的 Process.Start：参数按 Windows 的规则拼成一行（引号、反斜杠），不用 PowerShell 5.1 自己传参（它会把带引号的 JSON 弄坏）；
//   不重定向，程序直接接着用 ssh 的输入输出。npm 装的 .cmd 不直接起（cmd 会再解释一遍引号），找到包里真正的 .exe 或 .js（用 node 跑）。
// 和 sh 版一样：只读那边自己装好、登录好的程序；登录信息不看、不搬。

const MARK = '@@office@@';

/** PowerShell 的单引号字符串：里面什么都不会被解释。PowerShell 把弯的单引号（‘’‚‛）也当单引号，一样要双写 */
export const lit = s => `'${String(s).replace(/['‘’‚‛]/g, m => m + m)}'`;
/** 一个参数按 Windows 的规则（CommandLineToArgvW / C 运行库）加引号：程序收到的就是原样 */
export const winArg = a => {
  a = String(a);
  if (a && !/[\s"]/.test(a)) return a;
  return `"${a.replace(/(\\*)"/g, '$1$1\\"').replace(/(\\+)$/, '$1$1')}"`;
};
export const winLine = args => args.map(winArg).join(' ');

/** 第一段：读脚本、运行。变量名带 __ 免得和脚本里的撞上 */
const BOOT = "$ProgressPreference='SilentlyContinue';$__i=[Console]::OpenStandardInput();$__n=0;while(($__b=$__i.ReadByte()) -ne 10){if($__b -lt 48 -or $__b -gt 57){exit 97};$__n=$__n*10+$__b-48};$__a=New-Object byte[] $__n;$__o=0;while($__o -lt $__n){$__r=$__i.Read($__a,$__o,$__n-$__o);if($__r -le 0){exit 98};$__o+=$__r};. ([scriptblock]::Create([Text.Encoding]::UTF8.GetString($__a)))";
/** 连过去时跑的那条命令（固定的，不含玩家填的东西） */
export const BOOT_LINE = `powershell -NoProfile -NonInteractive -EncodedCommand ${Buffer.from(BOOT, 'utf16le').toString('base64')}`;
/** 送过去的东西：一行字节数，再是脚本 */
export const frame = script => { const b = Buffer.from(script, 'utf8'); return Buffer.concat([Buffer.from(`${b.length}\n`), b]); };

/** 每段脚本前面都有的：输出走原始标准输出 $OUT（W 写字、Say 写一行），$HOMEDIR 是家（%USERPROFILE%）。PowerShell 的变量名不分大小写，脚本里别再用 $out、$homedir，At 把 ~ 换成家 */
const PRE = String.raw`$ProgressPreference='SilentlyContinue'; $ErrorActionPreference='Continue'
$OUT=[Console]::OpenStandardOutput()
function W([string]$s){ $b=[Text.Encoding]::UTF8.GetBytes($s); $OUT.Write($b,0,$b.Length) }
function Say([string]$s){ W "$s$([char]10)"; $OUT.Flush() }
$HOMEDIR=$env:USERPROFILE; if(-not $HOMEDIR){ $HOMEDIR=[Environment]::GetFolderPath('UserProfile') }
function At([string]$d){ if($d -eq '~'){ return $HOMEDIR }; if($d -match '^~[\\/]'){ return (Join-Path $HOMEDIR $d.Substring(2)) }; return $d }
function Unix($t){ [DateTimeOffset]::new($t.ToUniversalTime()).ToUnixTimeSeconds() }
function IsFile([string]$f){ $f -and (Test-Path -LiteralPath $f -PathType Leaf) }
function First($l){ foreach($f in $l){ if(IsFile $f){ return $f } }; return $null }
`;
/** 找程序要看的文件夹：PATH，加上和这台电脑上 tools_find.js 一样的常见位置（npm 全局、WinGet、Scoop、Chocolatey、Node 自己的文件夹、Volta、官方安装脚本） */
const FIND = String.raw`
function Dirs {
  if($global:__dirs){ return $global:__dirs }
  $sc=$(if($env:SCOOP){$env:SCOOP}else{"$HOMEDIR\scoop"}); $ch=$(if($env:ChocolateyInstall){$env:ChocolateyInstall}else{"$env:ProgramData\chocolatey"})
  $seen=@{}; $out=@()
  foreach($d in @(($env:PATH -split ';') + @("$env:APPDATA\npm","$env:LOCALAPPDATA\Microsoft\WinGet\Links","$sc\shims","$ch\bin","$env:ProgramFiles\nodejs","$env:LOCALAPPDATA\Volta\bin","$HOMEDIR\.local\bin","$HOMEDIR\.opencode\bin","$HOMEDIR\.bun\bin"))){
    if(-not $d){ continue }; $d=$d.Trim().Trim('"'); if(-not $d -or $d -notmatch '^([A-Za-z]:|\\\\)'){ continue }
    if(-not $seen.ContainsKey($d)){ $seen[$d]=1; $out+=$d }
  }
  $global:__dirs=$out; return $out
}
function WinGet([string]$id,[string]$pat){ Get-ChildItem -LiteralPath "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Directory -Filter "$id*" -EA SilentlyContinue | ForEach-Object { Get-ChildItem -LiteralPath $_.FullName -File -Recurse -Depth 2 -EA SilentlyContinue | Where-Object { $_.Name -match $pat } } | Select-Object -First 1 | ForEach-Object { $_.FullName } }
function FindNode { $n=Get-Command node.exe -CommandType Application -EA SilentlyContinue | Select-Object -First 1; if($n){ return $n.Source }; return (First (Dirs | ForEach-Object { "$_\node.exe" })) }
function FindClaude {
  if(IsFile $env:CLAUDE_BIN){ return $env:CLAUDE_BIN }
  $c=First (Dirs | ForEach-Object { "$_\claude.exe"; "$_\node_modules\@anthropic-ai\claude-code\bin\claude.exe" }); if($c){ return $c }
  $c=First @("$HOMEDIR\.claude\local\claude.exe"); if($c){ return $c }
  $c=WinGet 'Anthropic.ClaudeCode' '^claude\.exe$'; if($c){ return $c }
  return (First (Dirs | ForEach-Object { "$_\node_modules\@anthropic-ai\claude-code\cli.js" }))
}
function FindCodex {
  if(IsFile $env:CODEX_BIN){ return $env:CODEX_BIN }
  $arch=$(if($env:PROCESSOR_ARCHITECTURE -eq 'ARM64'){'aarch64|arm64'}else{'x86_64|x64'})
  foreach($d in Dirs){
    $c=First @("$d\codex.exe"); if($c){ return $c }
    foreach($base in @("$d\node_modules\@openai\codex\node_modules\@openai","$d\node_modules\@openai","$d\..\lib\node_modules\@openai\codex\node_modules\@openai")){
      foreach($p in (Get-ChildItem -LiteralPath $base -Directory -Filter 'codex*' -EA SilentlyContinue | Sort-Object { $_.Name -notmatch $arch })){
        foreach($v in (Get-ChildItem -LiteralPath "$($p.FullName)\vendor" -Directory -EA SilentlyContinue | Sort-Object { $_.Name -notmatch $arch })){
          $c=First @("$($v.FullName)\bin\codex.exe","$($v.FullName)\codex\codex.exe"); if($c){ return $c } } } }
  }
  $c=WinGet 'OpenAI.Codex' '^codex(-(x86_64|aarch64)-pc-windows-msvc)?\.exe$'; if($c){ return $c }
  $c=First (Dirs | ForEach-Object { "$_\node_modules\@openai\codex\bin\codex.js" }); if($c){ return $c }
  if($env:OFFICE_NOREG -ne '1'){
    $k='HKCU:\Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\Repository\Packages'
    foreach($n in (Get-ChildItem -LiteralPath $k -EA SilentlyContinue | ForEach-Object { $_.PSChildName } | Where-Object { $_ -match '^OpenAI\.Codex_[\d.]+_(x64|arm64)__\w+$' } | Sort-Object { [version]($_ -replace '^OpenAI\.Codex_([\d.]+)_.*$','$1') } -Descending)){
      $c=First @("$env:ProgramFiles\WindowsApps\$n\app\resources\codex.exe"); if($c){ return $c } }
  }
  return $null
}
function FindGemini {
  if(IsFile $env:GEMINI_BIN){ return $env:GEMINI_BIN }
  return (First (Dirs | ForEach-Object { "$_\node_modules\@google\gemini-cli\bundle\gemini.js"; "$_\..\lib\node_modules\@google\gemini-cli\bundle\gemini.js" }))
}
function FindOpenCode {
  if(IsFile $env:OPENCODE_BIN){ return $env:OPENCODE_BIN }
  return (First (Dirs | ForEach-Object { "$_\opencode.exe"; "$_\node_modules\opencode-ai\bin\opencode.exe"; "$_\..\lib\node_modules\opencode-ai\bin\opencode.exe" }))
}
# .js 用 node 跑：返回 程序、参数开头；没有 node 就是空的
function Exe([string]$f){ if($f -match '\.[cm]?js$'){ $n=FindNode; if(-not $n){ return $null }; return @($n, ('"'+$f+'" ')) }; return @($f, '') }
# 跑一下、拿输出（标准输入给空的，不吃掉后面要给程序的输入）；超时就算了
function Cap([string]$f,[string]$a,[int]$ms=15000){
  $e=Exe $f; if(-not $e){ return $null }
  $psi=New-Object Diagnostics.ProcessStartInfo $e[0]; $psi.Arguments=$e[1]+$a; $psi.UseShellExecute=$false; $psi.CreateNoWindow=$true
  $psi.RedirectStandardInput=$true; $psi.RedirectStandardOutput=$true; $psi.RedirectStandardError=$true; $psi.StandardOutputEncoding=[Text.Encoding]::UTF8
  try { $p=[Diagnostics.Process]::Start($psi) } catch { return $null }
  $p.StandardInput.Close(); $t=$p.StandardOutput.ReadToEndAsync(); $null=$p.StandardError.ReadToEndAsync()
  if(-not $p.WaitForExit($ms)){ try { $p.Kill() } catch {}; return $null }
  $p.WaitForExit(); return @{ code=$p.ExitCode; out=$t.Result }
}
# 起程序，输入输出直接用 ssh 的；它退出了这边也退出
function Run([string]$f,[string]$a,[string]$cwd){
  $e=Exe $f; $psi=New-Object Diagnostics.ProcessStartInfo $e[0]; $psi.Arguments=$e[1]+$a; $psi.UseShellExecute=$false; $psi.WorkingDirectory=$cwd
  $p=[Diagnostics.Process]::Start($psi); $p.WaitForExit(); exit $p.ExitCode
}
`;
/** 那边存 Claude 对话的文件夹：填了就只看填的（它或者它下面的 .claude），没填就是 CLAUDE_CONFIG_DIR、~\.claude。放进 $D，没有就是空的 */
const DIR = to => `$D=$null; foreach($x in @(${to.dir ? `(At ${lit(to.dir)}), (Join-Path (At ${lit(to.dir)}) '.claude')` : `$env:CLAUDE_CONFIG_DIR, "$HOMEDIR\\.claude"`})){ if($x -and (Test-Path -LiteralPath "$x\\projects" -PathType Container)){ $D=$x; break } }`;
// 默认的位置不能写明：写明了，Claude Code 会去那个文件夹里找登录信息，变成“没登录”
const CONFIG = `if($D -and $D -ne "$HOMEDIR\\.claude"){ $env:CLAUDE_CONFIG_DIR=$D }`;

/** 一段完整的脚本 */
export const script = (body, find = false) => PRE + (find ? FIND : '') + body;
const say = w => `{ Say '${MARK} ${w}'; exit 0 }`;
/** 进 ta 的文件夹（make：没有就建），不在就报 nocd；$W 是完整的路径 */
const CD = (cwd, make) => `$W=At ${lit(cwd)}
${make ? 'try { $null=[IO.Directory]::CreateDirectory($W) } catch {}\n' : ''}if(-not (Test-Path -LiteralPath $W -PathType Container)) ${say('nocd')}
$W=(Get-Item -LiteralPath $W).FullName`;
const OK = `Say "${MARK} ok $([DateTimeOffset]::UtcNow.ToUnixTimeSeconds()) $HOMEDIR"`;

/** 起 Claude Code（far.launch 的 Windows 版）：报到行一样 */
export function launch(to, { cwd, make = false, args, mine = '' }) {
  return script(`${DIR(to)}
${to.dir ? `if(-not $D) ${say('nodir')}\n` : ''}${CD(cwd, make)}
$c=FindClaude; if(-not $c -or -not (Exe $c)) ${say('noclaude')}
${CONFIG}
${mine ? `function On { $r=Cap $c 'agents --json'; return [bool]($r -and $r.out.Contains(${lit(mine)})) }; if(On){ Start-Sleep 2; if(On) ${say('open')} }\n` : ''}$env:MCP_TOOL_TIMEOUT='86400000'
${OK}
Run $c ${lit(winLine(args))} $W
`, true);
}
/** 起 Codex app-server（far.launchCodex 的 Windows 版）：没装、没登录、文件夹没了都说清楚 */
export function launchCodex(to, { cwd, make = false, args, home = '' }) {
  return script(`${home ? `$env:CODEX_HOME=At ${lit(home)}\n` : ''}${CD(cwd, make)}
$c=FindCodex; if(-not $c -or -not (Exe $c)) ${say('nocodex')}
$r=Cap $c 'login status'; if(-not $r -or $r.code -ne 0) ${say('nologin')}
${OK}
Run $c ${lit(winLine(args))} $W
`, true);
}
/** 起 Gemini CLI 的 ACP（far.launchGemini 的 Windows 版）。请示规则写到那边的 ~\.animal_office\ 里 */
export function launchGemini(to, { cwd, make = false, args, policy = [] }) {
  return script(`${CD(cwd, make)}
$c=FindGemini; if(-not $c) ${say('nogemini')}
if(-not (Exe $c)) ${say('nonode')}
$g=$(if($env:GEMINI_CLI_HOME){$env:GEMINI_CLI_HOME}else{$HOMEDIR})
if(-not ($env:GEMINI_API_KEY -or $env:GOOGLE_API_KEY -or $env:GOOGLE_GENAI_USE_VERTEXAI -or $env:GOOGLE_GENAI_USE_GCA -or $env:GOOGLE_GEMINI_BASE_URL -or (IsFile "$g\\.gemini\\oauth_creds.json") -or (IsFile "$g\\.gemini\\.env") -or (IsFile "$g\\.gemini\\gemini-credentials.json"))) ${say('nogemlogin')}
$a=${lit(winLine(args))}
${policy.length ? `$P="$HOMEDIR\\.animal_office\\gemini_policy.toml"; $null=[IO.Directory]::CreateDirectory("$HOMEDIR\\.animal_office"); [IO.File]::WriteAllText($P, ${lit(policy.join('\n') + '\n')}); $a+=' --policy "'+$P+'"'\n` : ''}Say "${MARK} pwd $W"
${OK}
Run $c $a $W
`, true);
}
/** 起 OpenCode 的 ACP（far.launchOpenCode 的 Windows 版）：同样的开关，设置用 OPENCODE_CONFIG_CONTENT 带过去 */
export function launchOpenCode(to, { cwd, make = false, args = ['acp'], config = {} }) {
  return script(`${CD(cwd, make)}
$c=FindOpenCode; if(-not $c -or -not (Exe $c)) ${say('noopencode')}
$env:OPENCODE_DISABLE_CLAUDE_CODE='1'; $env:OPENCODE_PURE='1'; $env:OPENCODE_DISABLE_AUTOUPDATE='1'; $env:OPENCODE_CONFIG_CONTENT=${lit(JSON.stringify({ share: 'disabled', autoupdate: false, ...config }))}
Say "${MARK} pwd $W"
${OK}
Run $c ${lit(winLine(args))} $W
`, true);
}

/** 送一个文件过去：后面的输入原样写进文件，最后报写了多少字节 */
export const PUT = file => script(`$f=${lit(file)}; $up=Split-Path -Parent $f; if($up){ $null=[IO.Directory]::CreateDirectory($up) }
$s=[IO.File]::Create($f); $__i.CopyTo($s); $s.Close()
Say ''; Say '${MARK}'; Say ([string](Get-Item -LiteralPath $f).Length)
`);
/** 认一下那边：报家在哪；dir：这个文件夹在不在（在就报完整路径） */
export const READY = d => script(`Say ''; Say '${MARK}'; Say $HOMEDIR
${d ? `$x=At ${lit(d)}; if(Test-Path -LiteralPath $x -PathType Container){ Say (Get-Item -LiteralPath $x).FullName }` : ''}
`);
/** 那边装了哪几家：家、Claude、Codex、Gemini、OpenCode 各一行（没有就是空行） */
export const PROBE = () => script(`$a=FindClaude; if($a -and -not (Exe $a)){ $a='' }; $b=FindCodex; if($b -and -not (Exe $b)){ $b='' }; $g=FindGemini; if($g -and -not (Exe $g)){ $g='' }; $o=FindOpenCode
Say ''; Say '${MARK}'; Say $HOMEDIR; Say "$a"; Say "$b"; Say "$g"; Say "$o"
`, true);

// 读文件时让别的程序照样写（Claude Code 正开着的对话）；读多少就写多少，文件中途变短了补 0，免得后面错位
const BYTES = String.raw`
function OpenR([string]$f){ [IO.File]::Open($f,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]'ReadWrite,Delete') }
function Bytes($s,[long]$from,[long]$n){ $s.Position=$from; $buf=New-Object byte[] 65536; while($n -gt 0){ $r=$s.Read($buf,0,[int][Math]::Min($n,65536)); if($r -le 0){ break }; $OUT.Write($buf,0,$r); $n-=$r }; if($n -gt 0){ $OUT.Write((New-Object byte[] $n),0,$n) } }
`;
/** 列那边的 Claude 对话（places 的 LIST）：家、对话文件夹、每个对话“大小 时间 ./项目/编号.jsonl”、--open--、正开着的 */
export const LIST = to => script(`${DIR(to)}
Say ''; Say '${MARK}'; Say $HOMEDIR; Say "$D"
if(-not $D){ exit 0 }
foreach($p in (Get-ChildItem -LiteralPath "$D\\projects" -Directory -EA SilentlyContinue)){ foreach($f in (Get-ChildItem -LiteralPath $p.FullName -File -Filter '*.jsonl' -EA SilentlyContinue)){ Say "$($f.Length) $(Unix $f.LastWriteTime) ./$($p.Name)/$($f.Name)" } }
Say '--open--'
$c=FindClaude; if($c){ ${CONFIG}; $r=Cap $c 'agents --json'; if($r){ W $r.out } }
`, true);
/** 几段对话的头尾（places 的 PIECES）：每段“F 头 尾 大小 ./项目/编号.jsonl”再是那么多字节；seen 没变就只报 SAME */
export const PIECES = (to, files, head, tail, seen = 0) => script(`${DIR(to)}${BYTES}
Say ''; Say '${MARK}'
if(-not $D){ exit 0 }; $R="$D\\projects"
foreach($q in @(${files.map(lit).join(', ')})){
  $rel=$q -replace '^\\./',''; $l=$(if($rel.Contains('*')){ Get-ChildItem -Path (Join-Path $R $rel) -File -EA SilentlyContinue }else{ Get-Item -LiteralPath (Join-Path $R $rel) -EA SilentlyContinue })
  foreach($f in @($l)){ if(-not $f){ continue }
    $name="./$($f.Directory.Name)/$($f.Name)"; try { $s=OpenR $f.FullName } catch { continue }; $z=$s.Length
    ${seen > 0 ? `if($z -eq ${Math.floor(seen)}){ $s.Close(); Say "SAME $name"; continue }` : ''}
    if($z -le ${head + tail}){ $h=$z; $t=0 }else{ $h=${head}; $t=${tail} }
    W "F $h $t $z $name$([char]10)"; Bytes $s 0 $h; if($t -gt 0){ Bytes $s ($z-$t) $t }; $s.Close(); W "$([char]10)"
    ${files.length === 1 ? 'break' : ''}
  }
  ${files.length === 1 ? 'if(@($l).Count){ break }' : ''}
}
$OUT.Flush()
`);
/** 把做好的文件拿回来（places 的 FETCH）：和 sh 版一样的规矩、一样的输出 */
export const FETCH = (files, { since, dir, have, one, all }) => script(`${BYTES}
Say ''; Say '${MARK}'
$global:n=0; $global:had=${lit(have.map(h => `|${h}|`).join(''))}
function One([string]$f){
  if(-not (IsFile $f)){ return }; $i=Get-Item -LiteralPath $f; $z=$i.Length; $m=Unix $i.LastWriteTime
  if($m -lt ${Math.floor(since)} -or $z -le 0){ return }
  if($global:had.Contains("|$z $m $f|")){ return }
  if($z -gt ${one}){ W "B $z 0 $m $f$([char]10)"; return }
  $global:n+=$z; if($global:n -gt ${all}){ return }
  try { $s=OpenR $f } catch { return }
  $global:had+="|$z $m $f|"; W "F $z 0 $m $f$([char]10)"; Bytes $s 0 $z; $s.Close(); W "$([char]10)"
}
foreach($f in @(${files.filter(f => !/[\r\n]/.test(f)).map(lit).join(', ')})){ if($f){ One $f } }
${dir ? `Get-ChildItem -LiteralPath (At ${lit(dir)}) -File -Recurse -Depth 3 -EA SilentlyContinue | Select-Object -First 400 | ForEach-Object { One $_.FullName }` : ''}
$OUT.Flush()
`);
/** 一段对话里“发文件、写文件”的那几行，加上最后 4 MB（places 的 old） */
export const OLD = (to, id) => script(`${DIR(to)}${BYTES}
Say ''; Say '${MARK}'; Say $HOMEDIR
if(-not $D){ exit 0 }
$f=Get-ChildItem -Path "$D\\projects\\*\\${id}.jsonl" -File -EA SilentlyContinue | Select-Object -First 1; if(-not $f){ exit 0 }
$s=OpenR $f.FullName; $rd=New-Object IO.StreamReader($s,[Text.Encoding]::UTF8); $q=New-Object Collections.Generic.Queue[string]
while($null -ne ($l=$rd.ReadLine())){ if($l.Contains('"tool_use"') -and $l -match '"name":"(SendUserFile|Write|Edit|MultiEdit|NotebookEdit)"'){ $q.Enqueue($l); if($q.Count -gt 400){ $null=$q.Dequeue() } } }
foreach($l in $q){ W "$l$([char]10)" }
$z=$s.Length; $from=[Math]::Max(0,$z-4194304); $s.Position=$from; $buf=New-Object byte[] ($z-$from); $got=0; while($got -lt $buf.Length){ $r=$s.Read($buf,$got,$buf.Length-$got); if($r -le 0){ break }; $got+=$r }; $s.Close()
$k=[Array]::IndexOf($buf,[byte]10); if($k -ge 0 -and $k+1 -lt $got){ $OUT.Write($buf,$k+1,$got-$k-1) }
$OUT.Flush()
`);
/** 员工自己的对话在那边记成“程序调用”：改成普通的（places 的 visible）。old：请回来的旧对话，那边正开着就不动 */
export const VISIBLE = (to, id, old) => script(`${DIR(to)}
Say ''; Say '${MARK}'
if(-not $D){ exit 0 }
${old ? `$c=FindClaude; if(-not $c){ exit 0 }; ${CONFIG}; $r=Cap $c 'agents --json'; if(-not $r -or $r.out.Contains(${lit(id)})){ exit 0 }` : ''}
$L=[Text.Encoding]::GetEncoding(28591)
foreach($f in @(Get-ChildItem -Path "$D\\projects\\*\\${id}.jsonl" -File -EA SilentlyContinue)){
  $a=$f.Length; $t=$L.GetString([IO.File]::ReadAllBytes($f.FullName)); if(-not $t.Contains('"entrypoint":"sdk-cli"')){ continue }
  $ep=([regex]::Matches($t,'"entrypoint":"[a-z-]*"') | ForEach-Object { $_.Value } | Where-Object { $_ -ne '"entrypoint":"sdk-cli"' } | Select-Object -First 1); if(-not $ep){ $ep='"entrypoint":"cli"' }
  $tmp="$($f.FullName).office-tmp"; [IO.File]::WriteAllBytes($tmp,$L.GetBytes($t.Replace('"entrypoint":"sdk-cli"',$ep)))
  if((Get-Item -LiteralPath $f.FullName).Length -eq $a){ Move-Item -LiteralPath $tmp -Destination $f.FullName -Force } else { Remove-Item -LiteralPath $tmp -Force }
}
`, true);
