## Context mode

`context-mode` keeps large command outputs, logs, and web pages out of the conversation window:

- Prefer `ctx_execute` (or `ctx_batch_execute` for 3+ commands) instead of raw `run_command` whenever output may exceed ~20 lines or needs filtering, counting, aggregation, or log/test scanning — process it in code and print only the answer.
- Use `ctx_execute_file` instead of `read_file` when analyzing large structured files, logs, CSVs, or JSON without editing them; keep `read_file` for small files or ranges you are about to edit.
- Use `ctx_fetch_and_index` + `ctx_search` for web pages and `ctx_index` + `ctx_search` for large docs you will query more than once.
