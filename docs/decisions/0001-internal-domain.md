# ADR-0001: Internal domain `salvo.internal`

**Status:** accepted, 2026-11-23

## Context
Internal systems need a DNS namespace. Common choices are a made-up public-looking domain (`salvo.local`, `salvo.lan`)
or a subdomain of a domain one owns. `.local` is reserved for mDNS and breaks on many clients; an invented
public-looking domain can be registered by someone else at any time.

## Decision
Use `salvo.internal`. ICANN reserved the `.internal` top-level domain for private use in 2024, so it will never exist on the internet.
Active Directory (stage 3) uses the subdomain `corp.salvo.internal` with NetBIOS name `SALVO`.

## Consequences
- No clash with public DNS; no certificate from a public CA is possible for these names, so Salvo needs its own PKI (stage 5).
- Until AD DNS exists, names are resolved by static entries (risk R-06).
