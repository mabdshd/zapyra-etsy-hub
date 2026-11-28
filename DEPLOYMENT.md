# Production deployment runbook — Ubuntu / GitHub / Cloudflare Pages

## 1. Update and verify locally

Stop Vite. Back up your source and database first; keep the existing Google Sheet. Example paths (adjust as necessary):

```bash
cd ~/Projects
cp -a zapyra_v4 "zapyra_v4_backup_$(date +%Y%m%d_%H%M%S)"
unzip -o ~/Downloads/ZAPYRA-Hub-v4-rc.1.zip -d ~/Projects/
cd ~/Projects/zapyra_v4
```

Your existing `.env` is not overwritten by the archive. Back up data before migration. If your database already has 001 and 002, run **003_release_hardening.sql only** in its SQL Editor. For a new project run 001, 002, 003 in order. SQL 003 is transactional and does not delete existing rows. Its indexes, grant restrictions and identity guard need live validation.

```bash
node -v
npm install
npm test
npm run build
npm run preview
```

Use Node 24 (or Node >=22.16 and <25), preferably through nvm. Preview normally uses port 4173; read the terminal. Images previously stored at port 5173 are origin-specific, so they won't appear on 4173. New image batches are temporary. The build now requires the real Supabase URL and public key (not credentials). Review `npm audit --omit=dev --audit-level=high` and resolve any applicable high/critical findings; do not blindly use `npm audit fix --force`. Do not proceed if the build or workflow fails. Generate and retain `package-lock.json` from the install above.

## 2. Supabase release verification

- Prefer `zapyra-dev` for tests and `zapyra-prod` for real shop data. If you already have real records in your current project and need to retain them, back them up and verify this project before promoting it. Then create a separate development project. Do not accidentally switch to a new empty database expecting old data to appear. CSV import is not a complete migration; JSON export has no app-level restore yet. Full cross-project migration requires preserving relationships and mapping auth owner IDs.
- In Authentication create and confirm an owner user; disable public sign-up and anonymous sign-in. Enable MFA on your Supabase and GitHub administrative accounts. Review the Security Advisor and confirm RLS on all eight tables. Do not store customer details unnecessarily.
- Configure Auth Site URL to the deployed production URL after hosting. Set allowed redirect URLs narrowly if needed. Preview URLs should use the development database.
- Verify anon requests and a different authenticated account cannot read or change owner records. Verify duplicate SKU, stale revision, archived product, publication, linked supplier, pricing history protections.

Optional actual API smoke test: create two temporary confirmed users in the **development** project only. Run from project root (with development `.env`). This script creates a fake product and SKU and archives them afterward; it does not use service-role credentials. It is not a full security audit.

```bash
read -r -p 'Test account A email: ' ZAPYRA_TEST_EMAIL_A
read -rs -p 'Test account A password: ' ZAPYRA_TEST_PASSWORD_A; echo
read -r -p 'Test account B email: ' ZAPYRA_TEST_EMAIL_B
read -rs -p 'Test account B password: ' ZAPYRA_TEST_PASSWORD_B; echo
export ZAPYRA_TEST_EMAIL_A ZAPYRA_TEST_PASSWORD_A ZAPYRA_TEST_EMAIL_B ZAPYRA_TEST_PASSWORD_B
ZAPYRA_ALLOW_TEST_WRITES=YES npm run test:live
unset ZAPYRA_TEST_EMAIL_A ZAPYRA_TEST_PASSWORD_A ZAPYRA_TEST_EMAIL_B ZAPYRA_TEST_PASSWORD_B
```

Remove disposable test users after testing if no real records depend on them. Run all manual acceptance cases in TEST-REPORT.md. Never run the write test on the production database.

## 3. GitHub

Create a new empty private GitHub repository (e.g. `zapyra-hub`). From the project root:

```bash
git init
git branch -M main
git add .
git status --short
git diff --cached --stat
git commit -m "ZAPYRA Hub v4 release candidate"
git remote add origin https://github.com/YOUR_USERNAME/zapyra-hub.git
git push -u origin main
```

If a Git repository or remote already exists, check `git remote -v` and use the correct existing repository; do not reinitialize or blindly replace history. Confirm `.env`, backups, node_modules, dist and any credentials are not staged. Commit `package-lock.json`. The included GitHub Actions workflow runs npm ci, tests, build with a format-only placeholder configuration and runtime dependency audit. Wait for green checks before deploying. The CI placeholder is not used by Cloudflare. If a secret was committed earlier, revoke/rotate it; ignoring a file does not remove it from history.

## 4. Cloudflare Pages

Go to Workers & Pages, create a Pages project using Git integration, authorize the private GitHub repository and choose the following:

| Setting | Value |
|---|---|
| Production branch | main |
| Root directory | blank (if package.json is in repo root) |
| Build command | `npm test && npm run build` |
| Build output | `dist` |
| Framework | Vite / React or None with custom build settings |
| NODE_VERSION | 24 |
| VITE_SUPABASE_URL | production project HTTPS URL |
| VITE_SUPABASE_PUBLISHABLE_KEY | production project publishable key |

Set environment values in Cloudflare for **Production** and development credentials separately for **Preview** if enabling preview deployments. These VITE values are public browser configuration; authentication and RLS protect the data. Do not enter any secret key, service role, database password or login password into Cloudflare build variables. Keep Cloudflare Web Analytics or any other injected script disabled unless reviewed against CSP. Disable automatic production deployment or use protected main / explicit release approval until CI is green; the Cloudflare build itself also runs the unit tests. The app uses hash routing, so direct product URLs do not need server rewrites.

`public/_headers` is copied into `dist` by Vite. It includes CSP with hashes for the original inline tool scripts, anti-framing outside the site, content-type and referrer safeguards, indexing restrictions, and no-cache rules for the HTML and tools. If you edit embedded inline scripts, update the hashes and rerun tests. The included CSP permits standard *.supabase.co projects; custom Supabase domains would require configuration changes. These headers apply on Cloudflare, not ordinary Vite development. No image payloads go to Supabase. `robots.txt` discourages indexing, but is not authentication; even a private GitHub repo produces a publicly reachable site. Supabase Auth/RLS are the business-data boundary. The original prompt templates bundled with the app are public static source assets; user-edited prompts and records are private database data. If template secrecy matters, remove bundled seed content or restrict site access with an additional access gateway before publishing.

Official references:
- https://developers.cloudflare.com/pages/get-started/git-integration/
- https://developers.cloudflare.com/pages/configuration/build-configuration/
- https://developers.cloudflare.com/pages/configuration/headers/
- https://supabase.com/docs/guides/security/production-checklist
- https://supabase.com/docs/guides/platform/backups

## 5. Launch smoke test (production URL)

- Verify HTTPS and sign-in; a logged-out browser must not display any business records. Check the Network tab for the intended production project URL and no secret credentials.
- Verify security headers on both main and embedded tool HTML responses (DevTools or `curl -I https://YOUR_SITE.pages.dev/`). Check console for CSP errors, especially in image cleaning, clipboard and embedded pricing. No analytics scripts are required.
- Confirm local workflow: Source saves, three image steps remember different prompts, clean and download JPG/PNG/WebP, Listing prompt auto-fills actual supplier text, parse and save response, save recommended price separately from actual price. No images should be uploaded to Supabase. Test unsaved-change prompts on tab/route/back/reload/sign-out.
- Create a test product, add SKU and mapped options, verify mobile lookup from a second device, archive the test product. Verify the intended production record set; never publish fictitious listings on Etsy.
- Export CSV and JSON; independently take and verify an SQL dump. Keep important original/final photos separately on your computer. Do not clear old local browser images before download.
- Keep previous application and Google Sheet until you have verified data recovery. Free-tier Supabase can pause for inactivity and does not include downloadable automatic backups; schedule your own exports (at least weekly and before changes). For full database backup/restore follow Supabase CLI backup documentation, securely store schema/data/roles as appropriate, and test in a disposable environment. Do not commit dumps or credentials.

## 6. Maintenance and rollback

Use a development branch and preview environment for changes. Merge to main only after tests pass. Cloudflare deployment rollback can restore a prior frontend build; it does not roll back database migrations or business edits. Keep migration history, database exports and lockfile. If a migration fails, inspect the SQL error and stop; never rerun the initial schema over an existing database. Do not rely on local browser cache for order fulfillment during a Supabase outage; keep an up-to-date CSV backup. The current release has no offline cloud editing.
