// 测试用的假 ssh：把这台电脑上的 PowerShell（或 cmd）当成远程那台 Windows 电脑（2026-12-29）。
// 收和 ssh 一样的参数，像 Windows 上的 OpenSSH 服务那样用“登录 shell”跑最后那条命令：
//   FAKE_SSH_SHELL=powershell（默认，DefaultShell 是 PowerShell、DefaultShellCommandOption 是 -c）或 cmd（cmd.exe /c）；sh：当成登录 shell 是 sh 的（认系统时应该认成 posix）
// 那边的家：FAKE_SSH_HOME（USERPROFILE、APPDATA、LOCALAPPDATA 都放在里面），PATH 只有系统的几个文件夹加 FAKE_SSH_PATH，
// 这台电脑上真装的 Claude Code、Codex……都看不到。FAKE_SSH_ENV：那边多设的环境变量（JSON）。FAKE_SSH_HOSTS：认得的主机名（逗号隔开），别的当成找不到。
import { spawn } from 'node:child_process';
import path from 'node:path';

const a = process.argv.slice(2); let i = 0;
while (i < a.length && a[i].startsWith('-')) i += /^-[opiFlJLRDWbcEeImQS]$/.test(a[i]) ? 2 : 1;
const host = a[i] ?? '', command = a.slice(i + 1).join(' ');
if (process.env.FAKE_SSH_HOSTS && !process.env.FAKE_SSH_HOSTS.split(',').includes(host.replace(/^.*@/, ''))) {
  process.stderr.write(`ssh: Could not resolve hostname ${host}: No such host is known.\r\n`); process.exit(255);
}
const home = process.env.FAKE_SSH_HOME, sys = process.env.SystemRoot ?? 'C:\\Windows';
const env = Object.fromEntries(Object.entries(process.env).filter(([k]) => !/^(OFFICE_|FAKE_SSH_|CLAUDE|CODEX|GEMINI|GOOGLE|OPENCODE|ANTHROPIC|OPENAI|NODE_|npm_|SCOOP|Chocolatey|VOLTA|NVM|PSModulePath$|Path$)/i.test(k)));
Object.assign(env, { USERPROFILE: home, HOME: home, APPDATA: path.join(home, 'AppData', 'Roaming'), LOCALAPPDATA: path.join(home, 'AppData', 'Local'), ProgramFiles: path.join(home, 'Program Files'),
  PATH: [path.join(sys, 'System32'), path.join(sys, 'System32', 'WindowsPowerShell', 'v1.0'), path.join(sys, 'System32', 'Wbem'), ...(process.env.FAKE_SSH_PATH ?? '').split(';')].filter(Boolean).join(';'),
  OFFICE_NOREG: '1', ...JSON.parse(process.env.FAKE_SSH_ENV || '{}') });      // 远程脚本也认 OFFICE_NOREG=1：不去这台电脑的注册表里找桌面版 Codex
const shell = process.env.FAKE_SSH_SHELL, [exe, args] = shell === 'cmd' ? ['cmd.exe', ['/d', '/c', command]] : shell === 'sh' ? ['sh', ['-c', command]] : ['powershell.exe', ['-c', command]];
if (shell === 'sh') env.PATH = process.env.PATH;
const p = spawn(exe, args, { stdio: 'inherit', env, cwd: home, windowsHide: true, windowsVerbatimArguments: exe === 'cmd.exe' });
p.on('error', e => { process.stderr.write(String(e.message)); process.exit(255); });
p.on('exit', c => process.exit(c ?? 1));
