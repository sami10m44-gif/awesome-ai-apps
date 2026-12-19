#!/bin/bash
# Blocks destructive git commands. Fails closed: if the hook input cannot be
# parsed (jq missing or malformed JSON), the command is refused.

INPUT=$(cat)
if ! command -v jq >/dev/null 2>&1; then
  echo "BLOCKED: jq is not installed; refusing to allow the command." >&2
  exit 2
fi
if ! TOOL=$(printf '%s' "$INPUT" | jq -r '.tool_name // empty' 2>/dev/null); then
  echo "BLOCKED: could not parse hook input; refusing to allow the command." >&2
  exit 2
fi
# Only Bash calls carry a command. Other tools pass; a Bash call without a
# string command is refused, so schema drift cannot slip past the guard.
if [ -n "$TOOL" ] && [ "$TOOL" != "Bash" ]; then
  exit 0
fi
if ! COMMAND=$(printf '%s' "$INPUT" | jq -er '.tool_input.command | strings' 2>/dev/null); then
  echo "BLOCKED: hook input has no command string; refusing to allow it." >&2
  exit 2
fi

# Collapse runs of whitespace so "git  push" matches like "git push".
NORMALIZED=$(printf '%s' "$COMMAND" | tr -s '[:space:]' ' ')

# GIT matches "git" plus any global options before the subcommand,
# e.g. "git -C dir", "git -c key=value", "git --no-pager".
GIT='git( +-[^ ]+( +[^- ][^ ]*)?)*'
DANGEROUS_PATTERNS=(
  "$GIT +push"
  "$GIT +reset( +[^ ]+)* +--hard"
  "$GIT +clean( +[^ ]+)* +-[a-zA-Z]*f"
  "$GIT +clean( +[^ ]+)* +--force"
  "$GIT +branch( +[^ ]+)* +(-D|--delete +--force|--force +--delete|-d +-f|-f +-d|-[a-zA-Z]*D[a-zA-Z]*|-[a-zA-Z]*(d[a-zA-Z]*f|f[a-zA-Z]*d)[a-zA-Z]*)( |$|[;&|)])"
  "$GIT +checkout( +--)? +\\.( |$|[;&|)])"
  "$GIT +restore( +--?[^ ]+)* +\\.( |$|[;&|)])"
)

for pattern in "${DANGEROUS_PATTERNS[@]}"; do
  if printf '%s' "$NORMALIZED" | grep -qE "$pattern"; then
    echo "BLOCKED: '$COMMAND' matches a dangerous git pattern. The user has prevented you from doing this." >&2
    exit 2
  fi
done

exit 0
