# Release candidate 1 — verification report

## Executed here

- Node 22.16.0: `npm test` — 20 passed, 0 failed. Includes original 15 regressions plus currency-aware CSV import, SKU/monetary bounds, CSP script hashes, release files and full-export wiring.
- TypeScript transpile syntax diagnostics on five TypeScript source modules: no diagnostics.
- Strict standalone typecheck of core.ts, types.ts and assets.ts: passed.
- Node syntax checks for both new scripts: passed.
- Exact supplied prompts.json comparison: unchanged. Existing pricing and cleaner HTML engines are unchanged.
- Archive integrity check after packaging.

## Not executed / blockers

- `npm install` failed with EAI_AGAIN DNS resolution for registry.npmjs.org. No dependencies, verified package-lock.json, full dependency audit, full TypeScript typecheck, Vite build or browser regression results are available from this environment.
- No Supabase database or credentials available. Migration 003, actual authentication, SQL constraints, RLS, integration tests and cloud persistence are not verified. The opt-in live API smoke test is supplied but not executed.
- Cloudflare production deployment and CSP enforcement in a live browser are not verified. The CSP hash test is a static check, not a browser test.
- New data-router navigation protection is implemented but not browser-tested. It guards the major forms, not a complete draft recovery system. Refetches during editing and temporary images still require care. Always explicitly save and download before leaving.

## Required launch acceptance gate

Run these on your Ubuntu installation and test database; use the production URL for final smoke checks after deploying.

1. npm install, npm test, npm run build, npm run preview, runtime dependency audit and GitHub CI succeed. Verify desktop and mobile layouts and direct hash routes.
2. Apply 003 (and 001/002 only if not already applied). Verify SQL success and existing row counts. Test unauthenticated API denial and second owner read/write isolation, including foreign keys; run the optional live test in DEPLOYMENT.md. Check Security Advisor.
3. Create/edit/archive products and restore; test supplier CRUD, immutable SKU, duplicate case-insensitive SKU and last-active SKU retirement restriction for published records. Check stale revisions on two devices. Test actual publication prerequisites and actual vs recommended price separation.
4. Create, edit, archive, restore prompts; inspect version history. Use step 1 and 2 with different remembered selections and refresh/open another product/device. No file pickers in those steps.
5. Source title and multiline description correctly appear in Listing's full copied prompt; master prompt unchanged. Change supplier fields, save and verify. Missing placeholders warn. Parse ChatGPT numbered and JSON responses, confirm replacement and save; validate title/tags. Test unsaved form changes when clicking tabs/sidebar, browser Back, refresh, sign-out and cancel. Save then navigate without warning.
6. Step 3 accepts JPG/PNG/WebP; inspect warnings, automatic processing, individual and ZIP download, no new IndexedDB records and no image traffic to Supabase. Test old-image recovery if needed. Verify standalone tools and embedded pricing handoff; test local and hosted clipboard support and browser console CSP warnings.
7. Test CSV import with duplicates, invalid rows, regional AliExpress URLs, USD currency and explicit non-USD rejection. Confirm batch rollback. Compare exports with actual records, including prompt versions. Independently test SQL backup and restoration in disposable environment; app JSON restore is not implemented.
8. Test sign-out and login cache isolation, device change, supplier exact SKU lookup, published record and archived record retrieval, and network failure during save. No false saved status. Verify mobile behavior.
9. On production URL check headers, HTTPS, correct database environment, Auth configuration, no indexing, no business data before login, all core workflows. Confirm rollback plan and weekly backup. Keep old records until all checks pass.

RC1 is a release candidate pending these gates, not a certified production release.
