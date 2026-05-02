# Check Council Provider Status

Check the connectivity and configuration status of all AI providers.

## Instructions

Run the status check script using Bash:

```bash
bash ${CLAUDE_PLUGIN_ROOT}/scripts/check-status.sh
```

Display the script's output directly without any additional formatting. The script handles all presentation including:
- Connection status per provider (connected, timeout, auth error, not configured)
- Response times in milliseconds
- Configured model identifiers
- Summary count of available providers
