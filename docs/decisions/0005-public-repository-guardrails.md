# ADR-0005: Public repository with guardrails

**Status:** accepted, 2026-11-24

## Context
The repository is public. It must never contain secrets or workstation-specific identifiers.

## Decision
- `.gitignore` is the first file, written and tested (`git check-ignore -v`) before any code.
- Never committed: Terraform state and saved plans, `.terraform/`, `*.env`, private keys, password databases,
  and machine-specific values such as SSH public keys (kept in a gitignored `*.local.auto.tfvars`; a `.example` file is committed instead).
- Secrets come only from environment variables now, and from OpenBao from stage 4.
- Commit messages follow Conventional Commits (`feat:`, `fix:`, `docs:`, `chore:`).
- Pushing uses a deploy key limited to this one repository, not an account-wide key.
- Planned: a gitleaks pre-commit hook; GitHub push protection stays on as a safety net.

## Consequences
- Anyone can read and reuse the code; nobody gets access from it.
- A clone needs its own `keys.local.auto.tfvars` and credentials file before it works.
