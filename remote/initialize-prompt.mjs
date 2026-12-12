// Claude Code lets an SDK `initialize` request carry appendSystemPrompt, and that value replaces the
// CLI --append-system-prompt-file content instead of adding to it. Hosts such as T3 Code send their own
// prompt through initialize, which would silently drop the bridge instructions (how to call
// windows-workspace), so the relay merges them back into the initialize request.
export function standaloneClientLabel(client) {
  return client === 't3' ? 'T3 Code' : client === 'acp' ? 'ACP' : null;
}
export function standalonePlatformNotice(clientPlatform) {
  if (clientPlatform === 'darwin') {
    return [
      '## 当前本地宿主机平台：macOS（覆盖上文 Windows/PowerShell 约定）',
      '- 上文中的“Windows”字样仅对应底层桥接工具名称（`windows-workspace`），当前项目文件、命令行和本机 MCP 实际位于用户的 **macOS** 机器上（`WINDOWS_PROJECT_CWD` 为 POSIX 路径，如 `/Users/...` 或 `/Volumes/...`）。',
      '- `run` 操作的 `script` 在 macOS 上通过 `/bin/zsh -lc` 执行（而非 PowerShell）。请直接编写标准 zsh/bash 命令与 POSIX 路径，切勿使用 PowerShell 专有语法（如 `$LASTEXITCODE`、`$ErrorActionPreference`、Windows 盘符路径等）。',
      '- 忽略上文“## PowerShell”小节中的 PowerShell 专有写法；向用户展示或引用路径时始终使用原始 macOS POSIX 路径。',
    ].join('\n');
  }
  if (clientPlatform && clientPlatform !== 'win32') {
    return [
      '## 当前本地宿主机平台：Linux / POSIX（覆盖上文 Windows/PowerShell 约定）',
      '- 当前项目文件、命令行和本机 MCP 实际位于用户的 POSIX 机器上（`WINDOWS_PROJECT_CWD` 为 POSIX 绝对路径），仅底层桥接工具沿用 `windows-workspace` 名称。',
      '- `run` 操作的 `script` 通过本地 `/bin/bash -lc` 执行（而非 PowerShell）。请直接编写标准 bash 命令与 POSIX 路径，忽略“## PowerShell”小节。',
    ].join('\n');
  }
  return '';
}
export function standaloneBridgePrompt(instructions, client, projectContext = '', clientPlatform = '') {
  const label = standaloneClientLabel(client);
  const platformNotice = standalonePlatformNotice(clientPlatform);
  return [instructions.trim(), ...(platformNotice ? [platformNotice] : []), ...(label ? [`当前客户端：${label}。`] : []), ...(typeof projectContext === 'string' && projectContext.trim() ? [projectContext.trim()] : [])].filter(Boolean).join('\n\n');
}
export function mergeInitializeAppendPrompt(msg, { bridgePrompt = '', hostCliPrompt = '' } = {}) {
  if (msg?.type !== 'control_request' || msg.request?.subtype !== 'initialize') return msg;
  const hostPrompt = msg.request.appendSystemPrompt;
  if (typeof hostPrompt !== 'string' || !hostPrompt.trim()) return msg;
  const bridge = typeof bridgePrompt === 'string' ? bridgePrompt.trim() : '';
  if (!bridge || hostPrompt.includes(bridge)) return msg;
  const parts = [bridge];
  const cli = typeof hostCliPrompt === 'string' ? hostCliPrompt.trim() : '';
  if (cli && !hostPrompt.includes(cli)) parts.push(cli);
  parts.push(hostPrompt.trim());
  return { ...msg, request: { ...msg.request, appendSystemPrompt: parts.join('\n\n') } };
}
