# Build guide - you write it, this tells you where, what, and how to check it

Rules:
- One phase at a time, in order. Do not start a phase until its **✅ Check** passes.
- Each phase lists **WHERE** (file / place), **WHAT** it must do (requirements, not code),
  **RUN** (commands), **✅ CHECK** and **💬 interview** (be able to answer before moving on).
- Stuck for more than ~30 min on one item? Ask - paste the error.

| Phase | Topic | Runs on |
|---|---|---|
| 0 | Run the app locally | laptop |
| 1 | GitHub repo + branch protection | laptop + github.com |
| 2 | Dockerfile | laptop (Docker) or Linux VM |
| 3 | CI workflow: lint + test | GitHub Actions |
| 4 | SonarQube quality gate | SonarCloud + GitHub Actions |
| 5 | Docker build + Trivy scan in CI | GitHub Actions |
| 6 | AWS with Terraform: OIDC role, ECR, EKS | laptop → AWS |
| 7 | Helm chart + 3 environments | laptop → EKS |
| 8 | CD: push to ECR, deploy dev → staging → prod | GitHub Actions → AWS |
| 9 | Rollback | GitHub Actions / laptop |
| 10 | Hardening (bonus) | GitHub |

---

## Phase 0 - Run the app locally

**RUN** (in `task-api-cicd/`): `npm ci`, `npm run lint`, `npm test`, `npm start`, then the curl
commands from the README.

**✅ CHECK:** 10 tests pass; `curl localhost:3000/version` → `{"version":"dev"}`.
Then `APP_VERSION=abc123 npm start` → `/version` shows `abc123`.

**💬** Why is `app.js` separate from `server.js`? What does the SIGTERM handler in `server.js`
protect against during a Kubernetes rolling update?

---

## Phase 1 - GitHub repository

**WHERE:** github.com → new repo `task-api-cicd` (public = free SonarCloud + unlimited Actions minutes).

**WHAT / RUN** (in `task-api-cicd/` - it is inside another git repo, so make it its own repo):
```bash
git init -b main
git add . && git commit -m "task-api: initial app"
git remote add origin https://github.com/<you>/task-api-cicd.git
git push -u origin main
```
Work on branches from now on: `git switch -c feat/dockerfile` → push → Pull Request → merge.

**Branch protection** (Settings → Branches → add rule / ruleset for `main`): require a pull request;
require status checks to pass (add the CI check after Phase 3); block force pushes.

**✅ CHECK:** `node_modules/` and `coverage/` are NOT on GitHub (`.gitignore`).
A direct `git push` to `main` is rejected once protection is on.

**💬** Why protect `main`? What is a required status check?

---

## Phase 2 - Dockerfile

**WHERE:** `Dockerfile` and `.dockerignore` in the repo root.

**WHAT the Dockerfile must do:**
1. **Multi-stage:** stage `deps` installs production deps only (`npm ci --omit=dev`);
   final stage copies `node_modules` + `src/` + `package.json`. No tests, no eslint, no npm cache in the final image.
2. Base image `node:24-alpine` (or `-slim`), **pinned** to a version tag - never `latest`.
3. Copy `package*.json` **before** `src/` (layer caching: deps rebuild only when they change).
4. `ENV NODE_ENV=production`, `EXPOSE 3000`.
5. Run as **non-root**: `USER node` (the user already exists in the node image).
6. `CMD ["node", "src/server.js"]` - exec form, so SIGTERM reaches Node (not `npm start`: npm does not forward signals well).
7. Optional: `ARG APP_VERSION` + `ENV APP_VERSION=$APP_VERSION` so the image knows its SHA.

**WHAT `.dockerignore` must exclude:** `node_modules`, `coverage`, `test`, `.git`, `.github`,
`infra`, `deploy`, `docs`, `*.md`, `.env`.

**RUN:**
```bash
docker build -t task-api:local --build-arg APP_VERSION=local .
docker run --rm -p 127.0.0.1:3000:3000 task-api:local
docker images task-api                  # size
docker run --rm task-api:local id       # who runs the process?
```

**✅ CHECK:** `/health` works from the container; `id` shows `uid=1000(node)` not root;
image is < 200 MB; `docker run --rm task-api:local ls` shows no `test/`.
Stop with Ctrl+C → logs show "SIGTERM/SIGINT received, shutting down".

**💬** Multi-stage - why? Exec form vs shell form of CMD? Why non-root? What does `.dockerignore` speed up?

---

## Phase 3 - CI workflow: lint + test

**WHERE:** `.github/workflows/ci.yml`

**WHAT:**
- Triggers: `push` to `main` and `pull_request` (any branch).
- `permissions: contents: read` at the top (least privilege; jobs add more only when needed).
- `concurrency`: cancel an older run of the same branch when a new commit arrives.
- Job `test` on `ubuntu-latest`:
  `actions/checkout` → `actions/setup-node` (node 24, `cache: npm`) → `npm ci` → `npm run lint`
  → `npm run test:coverage` → upload `coverage/` with `actions/upload-artifact`.
- Fail fast: if lint fails, tests do not run.

**RUN:** push on a branch, open a PR.

**✅ CHECK:** green check on the PR. Then break it on purpose: change an `assert.equal` in the test
→ push → red, PR cannot be merged (add the check to branch protection now). Revert.

**💬** `npm ci` vs `npm install`? What does the npm cache save? Why `pull_request` and `push` both?

---

## Phase 4 - SonarQube quality gate

**WHERE:** sonarcloud.io (log in with GitHub, import the repo) + `sonar-project.properties` in
the repo root + a new job/steps in `ci.yml`.
(Alternative: self-hosted SonarQube in Docker on your Linux VM - same steps, different URL.)

**WHAT:**
- In SonarCloud: **turn OFF "Automatic Analysis"** (we analyse from CI so coverage is included).
  Create a token → GitHub repo → Settings → Secrets → Actions: `SONAR_TOKEN`
  (+ `SONAR_HOST_URL=https://sonarcloud.io`).
- `sonar-project.properties`: `sonar.projectKey`, `sonar.organization`, `sonar.sources=src`,
  `sonar.tests=test`, `sonar.javascript.lcov.reportPaths=coverage/lcov.info`,
  `sonar.qualitygate.wait=true` (the step FAILS if the quality gate fails).
- In `ci.yml`, after tests: checkout with `fetch-depth: 0` (Sonar needs history for "new code"),
  then the official `SonarSource/sonarqube-scan-action` (check its current major version) with the two env secrets.

**✅ CHECK:** SonarCloud dashboard shows the project with coverage ~90 %; the quality gate is
green. Add an unused function or a duplicated block → gate turns red → CI fails.

**💬** SonarQube vs ESLint vs Trivy - what does each find? What is a quality gate, what is "new code"?

---

## Phase 5 - Build the image + Trivy in CI

**WHERE:** `ci.yml`, a job `image` that `needs: test`.

**WHAT:**
- `docker build` the image tagged `task-api:${{ github.sha }}` (pass `APP_VERSION`).
- `aquasecurity/trivy-action` (pin a version): `scan-type: image`, `severity: HIGH,CRITICAL`,
  `ignore-unfixed: true`, `exit-code: 1` → the job fails on fixable HIGH/CRITICAL CVEs.
- Second Trivy step `scan-type: fs` on the repo (dependencies in package-lock + misconfigurations
  in the Dockerfile / Terraform / Helm).
- Optional: output `sarif` + `github/codeql-action/upload-sarif` → findings in the repo's **Security** tab
  (needs `permissions: security-events: write` on that job).
- No push yet - that needs AWS (Phase 6).

**✅ CHECK:** green. Then change the base image to an old one (e.g. `node:18-alpine3.17`) → Trivy
fails the build → change back.

**💬** What is a CVE? Why `ignore-unfixed`? Why scan the image AND the filesystem?
What if a CRITICAL has no fix yet (`.trivyignore` with an expiry + a ticket)?

---

## Phase 6 - AWS with Terraform: OIDC role, ECR, EKS

> 💰 **Cost:** EKS control plane ≈ $0.10/h (~$73/month) + nodes + NAT gateway.
> Build it, test, and `terraform destroy` at the end of each session.

**WHERE:** `infra/` in the repo. Region `ap-south-1`. State: S3 bucket (versioning + encryption)
created once by hand or a tiny bootstrap (same idea as MediBook's bootstrap) - with
`use_lockfile = true` for locking (Terraform 1.10+, no DynamoDB needed).

**WHAT (files and what each holds):**

| File | Contents |
|---|---|
| `versions.tf` | terraform `>= 1.10`, aws `~> 6.x` (check current), `backend "s3" {}` |
| `variables.tf` / `terraform.tfvars` | region, project name, `github_repo = "<you>/task-api-cicd"` |
| `oidc.tf` | `aws_iam_openid_connect_provider` for `token.actions.githubusercontent.com` (audience `sts.amazonaws.com`) |
| `iam.tf` | role `gha-task-api` with a trust policy that ONLY allows `repo:<you>/task-api-cicd:*` (better: `:ref:refs/heads/main` + `:environment:*`). Permissions: ECR push to that one repo, `eks:DescribeCluster` |
| `ecr.tf` | repository `task-api`: `image_tag_mutability = IMMUTABLE`, scan on push, lifecycle policy keep last 30 images |
| `vpc.tf` | `terraform-aws-modules/vpc/aws`: 2 AZs, public + private subnets, ONE NAT gateway (cost) |
| `eks.tf` | `terraform-aws-modules/eks/aws`: one cluster, one managed node group (2× t3.medium), **access entries**: you = cluster admin, GitHub role = edit access to namespaces `dev`, `staging`, `prod` only |
| `outputs.tf` | ECR URL, role ARN, cluster name |

Environments here = **3 namespaces in one cluster** (cheap). Real companies often use one cluster
(or account) per environment - know why.

**RUN:**
```bash
cd infra
terraform init -backend-config="bucket=<your-state-bucket>" -backend-config="key=task-api.tfstate" -backend-config="region=ap-south-1"
terraform fmt -recursive && terraform validate
terraform plan -out=tfplan
terraform apply tfplan          # ~15 min
aws eks update-kubeconfig --name <cluster> --region ap-south-1
kubectl get nodes
```
GitHub repo → Settings → Secrets/Variables → Actions: `AWS_ROLE_ARN`, `AWS_REGION`,
`ECR_REPOSITORY`, `EKS_CLUSTER`.

**✅ CHECK:** `kubectl get nodes` → 2 Ready. `aws ecr describe-repositories` shows `task-api`.
Trust policy contains your repo name (open it in the IAM console and read it).

**💬** How does GitHub OIDC work (who issues the token, what does AWS check)? Why is it better than
access keys in secrets? What does the `sub` condition prevent? Why IMMUTABLE tags?

---

## Phase 7 - Helm chart + 3 environments

**WHERE:** `deploy/helm/task-api/` → `Chart.yaml`, `values.yaml`, `values-dev.yaml`,
`values-staging.yaml`, `values-prod.yaml`, `templates/deployment.yaml`, `templates/service.yaml`,
`templates/_helpers.tpl` (optional: `templates/pdb.yaml`, `templates/hpa.yaml` for prod).

**WHAT:**
- Deployment: image `{{ .Values.image.repository }}:{{ .Values.image.tag }}` (tag is required, no default);
  env `APP_VERSION` = the tag; `readinessProbe` → `/ready`, `livenessProbe` → `/health`;
  resources requests + limits; `securityContext` runAsNonRoot, `runAsUser: 1000`,
  readOnlyRootFilesystem, drop ALL capabilities; RollingUpdate `maxUnavailable: 0`.
- Service: ClusterIP port 80 → 3000. (A LoadBalancer/Ingress is optional; `kubectl port-forward` is enough.)
- Values per env: dev 1 replica / small resources; staging 2; prod 3 + PodDisruptionBudget (+ HPA bonus).

**RUN (first by hand from the laptop, to learn - the pipeline does it later):**
```bash
helm lint deploy/helm/task-api -f deploy/helm/task-api/values-dev.yaml
helm template t deploy/helm/task-api -f deploy/helm/task-api/values-dev.yaml --set image.tag=x   # read the output
kubectl create namespace dev   # (and staging, prod)
```
Deploy by hand needs an image in ECR, so either push one manually now
(`aws ecr get-login-password | docker login ...`, tag, push) or wait for Phase 8.

**✅ CHECK:** `helm lint` clean; `helm template` output has the probes, limits, and the security context;
values-prod renders 3 replicas.

**💬** Why Helm over plain YAML? `values.yaml` vs `values-<env>.yaml`? readiness vs liveness? Why `maxUnavailable: 0`?

---

## Phase 8 - CD: push to ECR, deploy dev → staging → prod

**WHERE:** `.github/workflows/cd.yml` (or extend `ci.yml`), `scripts/smoke-test.sh`,
GitHub → Settings → **Environments**: `dev`, `staging`, `production`.

**WHAT:**
- Trigger: `push` to `main` only (PRs only run CI).
- `permissions: id-token: write, contents: read` (id-token = allowed to request the OIDC token).
- Job `publish` (needs the CI jobs to pass): `aws-actions/configure-aws-credentials` with
  `role-to-assume` → `aws-actions/amazon-ecr-login` → build, Trivy, push
  `<ecr>/task-api:${{ github.sha }}`. **Build ONCE** - every environment gets this exact image.
- Job `deploy-dev` (`environment: dev`, needs publish): configure AWS creds → `aws eks update-kubeconfig`
  → `helm upgrade --install task-api deploy/helm/task-api -n dev -f values-dev.yaml --set image.tag=${{ github.sha }} --atomic --wait --timeout 5m`.
  `--atomic` = if pods never get Ready, Helm rolls back by itself.
- Job `deploy-staging` (`environment: staging`, needs deploy-dev): same deploy, then run
  `scripts/smoke-test.sh`.
- `scripts/smoke-test.sh` (you write it): `kubectl port-forward` the service (or call its URL), then
  check `/health` = 200, `/version` = the expected SHA, POST then GET a task. Any failure → `exit 1`.
- Job `deploy-prod` (`environment: production`, needs deploy-staging): same deploy.
  In the `production` environment settings: **Required reviewers** = you, and
  **Deployment branches** = `main` only.
- Reuse: put the deploy steps in a **reusable workflow** (`.github/workflows/deploy.yml` with
  `on: workflow_call`, inputs `environment`, `namespace`, `values_file`) and call it 3 times.

**✅ CHECK:** merge a PR → dev deploys automatically → staging deploys + smoke test passes →
prod waits for your approval (yellow "Review deployments") → approve → prod deploys.
`kubectl -n prod get pods` + `curl /version` via port-forward = the merged commit SHA.
Break the smoke test on purpose (expect a wrong version) → prod never starts.

**💬** Continuous delivery vs continuous deployment? Why build once and promote the same image?
What does `environment:` give you (approvals, secrets per env, history)? `--atomic` - what happens on failure?
Push-based CD (this project) vs pull-based GitOps (Argo CD, MediBook) - pros and cons?

---

## Phase 9 - Rollback

**WHERE:** `cd.yml` gets a `workflow_dispatch` trigger with inputs `environment` and `image_tag`.

**WHAT:** two ways, know both:
1. **Fast (incident):** `helm rollback task-api <revision> -n prod` (find it with `helm history task-api -n prod`).
   Or `kubectl rollout undo deployment/task-api -n prod` (but Helm then disagrees with the cluster - know why Helm rollback is better here).
2. **Pipeline way (audited):** run the workflow manually with `image_tag=<older sha>` → it deploys
   that tag through the same steps (the old image still exists - ECR lifecycle keeps 30, tags immutable).

**✅ CHECK:** deploy a commit that changes `/version` text or a response → roll back with each method →
`/version` shows the previous SHA again.

**💬** How do you roll back in < 5 minutes? Why does an immutable tag make rollback safe?
What about database migrations when rolling back (this app has none - but be ready for the question)?

---

## Phase 10 - Hardening (bonus, very interview-friendly)

- Pin third-party actions to a **commit SHA** (not `@v4`) + **Dependabot** for `github-actions` and `npm`
  (`.github/dependabot.yml`).
- `CODEOWNERS` - changes to `infra/` and `.github/` need your review.
- Secret scanning: GitHub push protection or a `gitleaks` step.
- SBOM: `trivy image --format cyclonedx` (or `anchore/sbom-action`) uploaded as an artifact; sign the image with `cosign`.
- Job summary: write the image tag + Trivy result to `$GITHUB_STEP_SUMMARY`.
- Notifications: Slack/Teams message on prod deploy success/failure.

---

## Finished = you can do this without notes
1. Draw the pipeline on a whiteboard and explain every arrow.
2. Explain each gate: what fails it, and what you do when it fails.
3. Show a PR blocked by a failing test, a red quality gate, and a CRITICAL CVE.
4. Deploy to prod with an approval, then roll back - and explain the two rollback methods.
5. `terraform destroy` - and confirm in the AWS console that nothing is left billing you.
