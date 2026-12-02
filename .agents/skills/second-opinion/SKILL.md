---
name: second-opinion
description: MANDATORY second opinion from the other AI model, as a threaded read-only planning partner. Claude Code asks Codex and Codex asks Claude. ALWAYS load this skill and engage the other model for any significant planning (not just complex - any non-trivial decision with tradeoffs), architectural choices, tradeoff analysis, code reviews, and rubber-ducking. Engage it BEFORE finalizing a plan or review, not after. Replaces the `codex-planning` skill.
---

# Second opinion from the other model

The other model is a planning partner through threaded conversations.  Use it as the default for any significant work, not as a fallback.

- If you are Claude Code, the other model is Codex: `--via codex`.
- If you are Codex, the other model is Claude: `--via claude`.

Both run read-only.  The partner reads the repository in the current directory and cannot change it.

## When to use it

- Any significant planning.  Any non-trivial decision with tradeoffs counts.
- Architectural decisions and design choices.
- Code reviews.  Get a second read on the issues you found, and let the partner challenge them.
- Rubber-ducking a problem to find gaps in your thinking.

Before committing to an approach, writing a non-trivial chunk of code, or delivering a review, check that you engaged the other model.  If not, do it now.

## Starting a thread

Pick a thread directory under the scratchpad, one per topic.  The prompt goes on stdin, so it can be long and needs no quoting.  The reply prints to stdout and is also saved as `reply.md` in the thread directory.

```bash
~/.agents/skills/second-opinion/ask --via codex <scratchpad>/second-opinion/<topic> <<'EOF'
Help me plan...
EOF
```

## Continuing a thread

Run the same command with the same thread directory.  The script resumes the thread it finds there.

```bash
~/.agents/skills/second-opinion/ask --via codex <scratchpad>/second-opinion/<topic> <<'EOF'
What about X vs Y?
EOF
```

A failed turn exits non-zero and leaves no `reply.md`, so an old answer is never mistaken for a new one.

## Blocking or background

A turn takes seconds to several minutes.

- Block, with a ten-minute timeout, when the next step depends on the answer.
- Run it in the background when you have independent work to do meanwhile.  For example, start the partner on a diff, do your own review pass, then read `reply.md` and compare findings.

## Best practices

- Start threads before diving into implementation, not after.
- Keep threads focused, one topic per thread.
- Point the partner at files by path instead of pasting them.  It can read the repository.
- Use several exchanges to refine an idea before committing to it.
- For code reviews, give the diff or the base branch and your initial findings, then ask the partner to challenge them.

## Weighing the output

The partner is a second opinion, not an authority.  Models over-engineer: extra abstraction layers, defensive checks for cases that cannot happen, configuration nobody asked for.

- Verify each claim against the code before acting on it.  The partner can be confidently wrong about what a file does.
- Accept a finding only if you can name the concrete input or state that breaks.  Drop speculative risks.
- Prefer the smallest change that solves the stated problem.  When the partner proposes more, take the core fix and leave the rest.
- Push back in the thread when a suggestion is overbuilt.  Ask for the minimal version.
- When reporting to Tammer, say which suggestions you rejected and why, in one line each.

## How it works

`ask` wraps `codex exec` (profile `planner`, read-only sandbox) and `claude --print` (plan mode, edit tools disabled).  Both get the same partner instructions from `planner.md` in this directory.
