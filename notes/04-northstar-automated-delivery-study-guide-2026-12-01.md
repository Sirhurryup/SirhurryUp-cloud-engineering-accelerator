# Northstar Automated Delivery — Project 04
## Engineering study guide and continuity checkpoint
**December 1, 2026 | SirhurryUp Eight-Week Cloud Engineering Accelerator**

## Mission
I am building a continuous delivery pipeline that builds, tests, scans and publishes a container image, with a human-controlled production release. Today's milestone is automated build and runtime verification, not completed production delivery.

## What I accomplished
- Created `.github/workflows/04-ci.yml` and verified GitHub-hosted runner execution.
- Observed an empty workspace before checkout and tracked repository files after checkout.
- Reused the Project 03 Dockerfile and Flask application rather than duplicating source.
- Built `northstar-flask:ci`, started `northstar-ci`, and verified `/health`.
- Diagnosed a failed health check and implemented broader retries and conditional diagnostic logging.
- Implemented cleanup regardless of earlier step outcome.

## Concepts and commands
An event triggers a workflow; a job groups steps; a runner executes them. `uses` invokes an action; `run` executes a shell command. Checkout retrieves tracked source, not installed dependencies. Git does not track empty directories.

```bash
ls -la 03-containerized-application
cat 03-containerized-application/Dockerfile
ls -la 03-containerized-application/app/
cat 03-containerized-application/app/app.py
docker build -t northstar-flask:ci 03-containerized-application
docker run -d --name northstar-ci -p 8000:8000 northstar-flask:ci
curl -f --retry 5 --retry-delay 2 --retry-all-errors http://localhost:8000/health
docker logs northstar-ci
docker rm -f northstar-ci || true
```

The build context supplies files to Docker. COPY transfers files; RUN executes during build; CMD specifies default container startup. `-d` allows subsequent steps to execute while the container runs. `-p` maps host to container port. `curl -f` fails on HTTP errors of 400 or greater. Five retries means up to six total attempts. The retry delay is two seconds. `--retry-all-errors` covers connection resets as well as other errors. A future improvement is bounded request timeouts and explicit JSON validation; the current command checks HTTP transfer success, not the semantic content of the response.

## Reconstructed workflow
Based on the session's reviewed snippets and execution evidence; not a fresh read of the remote file.

```yaml
name: Northstar CI
on:
  push:
    branches:
      - main
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - name: Checkout repository
        uses: actions/checkout@v5
      - name: Verify runner environment
        run: uname -a
      - name: Working directory
        run: pwd
      - name: List directory contents
        run: ls -la
      - name: Build Docker image
        run: docker build -t northstar-flask:ci 03-containerized-application
      - name: Start Docker container
        run: docker run -d --name northstar-ci -p 8000:8000 northstar-flask:ci
      - name: Verify application health
        run: curl -f --retry 5 --retry-delay 2 --retry-all-errors http://localhost:8000/health
      - name: Inspect container logs
        if: failure()
        run: docker logs northstar-ci
      - name: Cleanup Docker container
        if: always()
        run: docker rm -f northstar-ci || true
```

## Engineering incident: exit code 56
The first runtime test failed with `Recv failure: Connection reset by peer`. The container startup step succeeded, and cleanup executed despite failure. The original retry flag handled connection refusal, not this reset. I replaced it with `--retry-all-errors` and added logs before cleanup. The next execution again encountered a reset, retried after two seconds, and returned `{"status":"healthy"}`. Diagnostic logging was skipped as expected. This supports a startup-readiness race hypothesis but does not prove the root cause. Latest cleanup and overall job status are not visible in the supplied screenshot. The earlier failed run did verify cleanup execution.

## Git safety workflow
Save in VS Code first. From repository root:

```bash
git status --short
git fetch origin
git log --oneline HEAD..origin/main
git log --oneline origin/main..HEAD
# Stop and reconcile unexpected changes or incoming commits before proceeding.
git add .github/workflows/04-ci.yml
git diff --cached --name-only
git diff --cached
git commit -m "Improve health check retries and add diagnostic logging"
git push origin main
git status --short
```

Never stage unrelated files. `origin/main` is a remote-tracking reference; `origin main` is the remote and branch argument pair. `git push` works with an appropriate configured upstream. A commit without staged changes does not create a commit. Save, stage, verify, commit, push, verify. A commit message supplied by the mentor does not replace this sequence.

## Knowledge check and answer key
1. Why continuous delivery rather than continuous deployment? Production release requires human approval.
2. What happens if tests fail? By default the job fails and ordinary subsequent steps are skipped.
3. What executes a workflow job? A runner.
4. Does a main-only push trigger run on a development branch push? No.
5. Why was the initial runner workspace empty? No checkout had occurred.
6. What does checkout do? Retrieves tracked source; does not install application dependencies.
7. What is the base image? `python:3.11-slim`.
8. Which instruction installs dependencies? `RUN pip install --no-cache-dir -r requirements.txt`.
9. What happens without COPY requirements.txt? The install fails because the file is missing.
10. What port does Gunicorn listen on? 8000.
11. Which instruction defines startup? CMD.
12. Does successful image construction prove application health? No; runtime must be tested.
13. What endpoints exist? `/health` returns JSON status healthy; `/` returns the welcome string.
14. Why test `/health`? It is the dedicated HTTP health endpoint; it does not check external dependencies.
15. Why detached mode? Subsequent steps must execute while the container runs.
16. What does exit code zero mean? Success; nonzero indicates unsuccessful execution.
17. What happens if retries are exhausted? curl returns nonzero and the health step fails.
18. What runs cleanup despite prior failure? `if: always()`.
19. What does `|| true` do? Masks a nonzero removal exit status, not earlier job failures. It can hide unexpected removal errors too.
20. Why logs before cleanup? Removing the container can remove access to its logs.
21. Why did the retry strategy change? Connection reset was not covered by the original connection-refused retry flag.

## Dated continuity checkpoint
**Independent competency demonstrated:** relative-path directory and file inspection; Docker build/run/removal command construction; identifying Flask endpoints and runtime versus build verification; interpreting nonzero exit codes; constructing YAML run steps; reconstructing Git safety sequence with occasional syntax corrections; constructing diagnostic step with `failure()`.

**Guided or requiring reinforcement:** COPY versus RUN initially confused; detached-mode rationale; URL syntax and flag spelling; `if: always()` versus `|| true`; separating YAML condition and command; remote reference versus push arguments; save-before-stage discipline; retry strategy and diagnostic design introduced by mentor. Do not treat these as independently mastered.

**Evidence:** commits `1a20ff3` initial CI, `952c74b` checkout, `a4b1207` Docker build and checkout upgrade, `deb1f2f` startup/health/cleanup. Final correction reported pushed; hash and final clean status not supplied. Latest screenshot verifies health success and skipped diagnostics. Checkout deprecation resolution not explicitly verified. No AWS resources provisioned today.

**Next exact step:** confirm final run cleanup and overall status, then begin Trivy image vulnerability scanning. Explain severity and failure policy before modifying YAML. Preserve the continuous delivery approval requirement. Remaining Project 04 work: scanning, AWS OIDC least privilege, ECR publishing, EC2 deployment validation/rollback, documentation and cleanup. Project 04 is not yet complete. No replacement curriculum is authorized.

**Mentorship method:** WHY → ACTION → EVIDENCE → VERIFY → NEXT; one meaningful step at a time; explain new syntax before independent retrieval; preserve Git safety; document actual evidence and distinguish guided from independent competency.
