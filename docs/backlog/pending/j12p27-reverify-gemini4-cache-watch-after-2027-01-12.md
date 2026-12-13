---
title: Re-verify Gemini 4 cache-watch TTL after the 2027-01-12 API shift
priority: p2
section: guardrails
topics:
    - cache
    - gemini
---
Google's Gemini 4 implicit caching update (effective 2027-01-12) introduces a
guaranteed minimum 5-minute TTL and a `1.25x` cache-write surcharge. Once live,
measure `cached_content_token_count` survival in real `agy` sessions against
`settings/cache-watch.json` (`300s`) and confirm whether `PreToolUse`
`decision: "ask"` renders cleanly across CLI, IDE, and App surfaces.

Closes when: a real-session check after 2027-01-12 confirms the `300s` TTL and
UI prompt behavior, updating `settings/cache-watch.json` if needed.
