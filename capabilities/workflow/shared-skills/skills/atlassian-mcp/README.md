# Atlassian MCP setup

This file is for the person configuring the harness. The agent instructions are in `SKILL.md`.

Use the Node.js line declared by `workflow/node`. `workflow/agent-tools` installs mcporter there and initializes
`~/.mcporter/mcporter.json` only if absent. If you already own that configuration, add this entry yourself under
`mcpServers`:

```json
"atlassian": {
  "command": "npx",
  "args": ["-y", "mcp-remote", "https://mcp.atlassian.com/v1/mcp"]
}
```

Run `npx -y mcp-remote https://mcp.atlassian.com/v1/mcp` and authorize in the browser. Then run
`mcporter call atlassian.getAccessibleAtlassianResources` to find your Cloud ID. Keep the Cloud ID and OAuth state
out of shared configuration and evidence. Repeat authorization if it expires. The `mcp-remote` launch is unpinned
and may fetch from npm.
