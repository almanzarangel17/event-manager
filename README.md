# Event Manager

A full-stack event and campaign operations platform built with Next.js, TypeScript, React, and Supabase. It centralizes event planning, participant management, controlled file imports, approvals, audit trails, and role-based administration.

## Highlights

- Role-based authentication and administration
- Event and campaign workflows with approval controls
- Supabase/PostgreSQL migrations, policies, seed data, and database tests
- Spreadsheet import validation and quarantined-file scanning
- Audit-oriented security and operational documentation
- Unit, accessibility, end-to-end, and database test suites

## Stack

- Next.js 16 and React 19
- TypeScript and Tailwind CSS
- Supabase authentication, storage, and PostgreSQL
- Vitest, Playwright, and axe accessibility testing

## Local development

Create a local environment file from your own Supabase project. Environment files and credentials are intentionally excluded from this public repository.

```powershell
cd apps/web
npm install
npm run dev
```

Useful checks:

```powershell
npm run lint
npm run typecheck
npm test
npm run build
```

See `docs/` for local development, security, staging, and production-readiness guidance.
