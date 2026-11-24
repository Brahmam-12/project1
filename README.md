# task-api - Production-grade CI/CD pipeline (Project 1)

A deliberately small REST API. The app is not the point; **the pipeline around it is**.

```
Developer ─▶ GitHub ─▶ GitHub Actions
                         │
        lint + test ─▶ SonarQube ─▶ docker build ─▶ Trivy
                         │
                  push to ECR (tag = commit SHA, via OIDC - no AWS keys)
                         │
          ┌──────────────┼──────────────┐
          ▼              ▼              ▼
         DEV          STAGING          PROD
       (auto)     (auto + smoke test) (manual approval)
```

**Build it step by step: [docs/BUILD-GUIDE.md](docs/BUILD-GUIDE.md).**

## The app

| Endpoint | Purpose |
|---|---|
| `GET /health` | liveness probe |
| `GET /ready` | readiness probe (503 while shutting down) |
| `GET /version` | the running build (`APP_VERSION` = commit SHA) - used by the smoke test |
| `GET/POST /api/tasks`, `GET/PATCH/DELETE /api/tasks/:id` | the API (in-memory, no database) |

| Env var | Default | |
|---|---|---|
| `PORT` | `3000` | |
| `APP_VERSION` | `dev` | set by the pipeline to the git SHA |

## Run locally (Node.js 22+)

```bash
npm ci                  # exact versions from package-lock.json
npm run lint            # ESLint
npm test                # 10 tests
npm run test:coverage   # + coverage/lcov.info (for SonarQube)
npm start               # http://localhost:3000

curl localhost:3000/health
curl -X POST localhost:3000/api/tasks -H "content-type: application/json" -d '{"title":"learn CI/CD"}'
curl localhost:3000/api/tasks
```

## Project layout (✅ given, ✍️ you write it - see the guide)

```
task-api-cicd/
├── src/  test/  package.json  eslint.config.js      ✅ the app
├── Dockerfile  .dockerignore                         ✍️ Phase 2
├── .github/workflows/ci.yml                          ✍️ Phase 3-5
├── sonar-project.properties                          ✍️ Phase 4
├── infra/            Terraform: OIDC role, ECR, EKS  ✍️ Phase 6
├── deploy/helm/task-api/  chart + values-<env>.yaml  ✍️ Phase 7
├── .github/workflows/cd.yml                          ✍️ Phase 8-9
└── scripts/smoke-test.sh                             ✍️ Phase 8
```
