# MOONRIDE GO Security V1

Status: **implementation plan / controls not yet activated in production**  
Scope: Passenger (MoonrideGo), Driver (MoonrideDrive), Master Admin, GitHub Actions, Supabase services and operational backups.

## Security principles
- Least privilege; separate passenger, driver and master-admin permissions.
- Preserve existing production data. Apply database changes only through reviewed, ordered SQL migrations and verify rollback/recovery before execution.
- No service-role keys, Mapbox secret tokens, private OAuth credentials or other server secrets in client apps, repository files, logs, screenshots or build artifacts.
- Security controls must not lock out the sole Master Admin: establish and test a recovery path before enforcing MFA, VPN/IP rules or account lockout.
- Security hardening is not considered complete until automated checks and controlled runtime tests pass.

## Controls

### Identity and admin access
- [ ] Require MFA for every administrator account, with recovery codes and a documented break-glass account procedure.
- [ ] Admin console access restricted through an approved VPN or IP allowlist. Determine deployment/proxy topology first; never trust client-supplied IP headers.
- [ ] Enforce role authorization server-side (Master Admin / admin scopes); UI visibility is not authorization.
- [ ] Re-authenticate for sensitive actions (role changes, driver approval, voucher/tariff changes, wallet operations, exports).
- [ ] Rate-limit authentication and apply progressive lockout/alerting for suspicious attempts without enabling easy denial-of-service against admins.

### Application and dependencies
- [ ] Update and regularly scan Flutter, Vue/Node, app dependencies, SDKs and CMS/themes/plugins if any are present.
- [ ] Pin dependency versions and review lockfile changes; remove unsupported/unused packages after impact review.
- [ ] Add secret scanning and dependency vulnerability checks to GitHub Actions.
- [ ] Restrict workflow permissions to minimum required; protect release workflows and require reviewed pull requests.
- [ ] Keep public/client tokens scoped to appropriate read-only client use. Server secrets remain server-side.

### Data and Supabase
- [ ] Audit Supabase RLS on every exposed table and Storage bucket; verify passenger/driver/admin access with positive and negative tests.
- [ ] Confirm service-role credentials are only used by trusted server-side functions and never shipped to clients.
- [ ] Review Edge Function authentication, input validation, rate limiting, CORS and audit events.
- [ ] Record sensitive administrative operations in append-only audit logs with actor, action, target, timestamp and outcome; avoid logging credentials or unnecessary personal data.

### Integrity, backups and recovery
- [ ] Establish file/config integrity monitoring for production deployments and alert on unexpected changes.
- [ ] Maintain encrypted, offline/immutable backups of database and essential configuration (excluding plaintext secrets).
- [ ] Define backup cadence, retention, responsible owner and recovery objectives (RPO/RTO).
- [ ] Perform documented restore drills in an isolated environment and record the result before claiming backup readiness.

### Incident response
- [ ] Create an incident-response plan with named role assignments: incident lead, technical responder, communications/privacy lead and backup.
- [ ] Define severity levels, alert channels, containment steps, evidence preservation, credential rotation, recovery and post-incident review.
- [ ] Run a tabletop exercise and retain its outcomes.

## Safe implementation sequence
1. Read-only inventory and threat/risk review of all three apps, workflows, Supabase RLS/Storage/Edge Functions and auth flows.
2. Implement repository-side safeguards (secret/dependency scanning, least-privilege workflow permissions) on a dedicated branch; validate CI.
3. Implement admin MFA and server-side role enforcement in a test environment, with recovery verified before enforcement.
4. Pilot VPN/IP restriction after identifying trusted proxy/network configuration and validating Master Admin recovery.
5. Add audit events, monitoring, backup procedures and incident-response materials; test restore and incident scenarios.
6. Run role-based negative tests, build checks and controlled device/runtime tests. Deploy only after explicit release approval.

## Verification checklist
- [ ] Passenger cannot read or mutate another passenger's data.
- [ ] Driver cannot access passenger/admin-only records or elevate roles.
- [ ] Admin access without MFA is denied after enforcement; recovery path works.
- [ ] Admin console rejects requests outside the approved network policy after pilot.
- [ ] No secret scanners detect credentials in source, commits or build outputs.
- [ ] CI dependency scan reports are reviewed and actionable issues resolved or documented.
- [ ] Backup restore succeeds in an isolated environment.
- [ ] Incident response exercise completed.
- [ ] No production Supabase data or auth settings changed without a separately reviewed migration/change plan.

## Explicit non-goals for this initial commit
This document does not activate MFA, VPN/IP restrictions, RLS changes, monitoring agents, backups, credential rotation, or production deployment. Those require code/config audits and staged verification.
