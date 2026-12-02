# Project 04 — Northstar Automated Delivery
## Engineering study guide | December 2, 2026

### Mission and outcome
I extended Project 03 rather than duplicating its Flask application. GitHub Actions built, tested, scanned and published immutable images. I deployed two releases on EC2 and verified both manual and scripted rollback. Deployment is human-initiated, not a GitHub Actions deployment job. AWS resources were removed after validation. The final post-cleanup CI run is not yet verified.

### Architecture and decisions
Git push → GitHub runner → Docker build → runtime health test → Trivy HIGH/CRITICAL gate → OIDC → ECR → human selects SHA → EC2 Bash script → Gunicorn/Flask → health check. The EC2 host uses Session Manager, not SSH. It has outbound HTTPS connectivity and a public IP in the existing lab subnet; application port 8000 binds only to localhost. Separate IAM roles isolate publishing from retrieval. ECR uses immutable tags. No load balancer, automatic rollback, or zero-downtime deployment was implemented.

### Commands and reasoning
```bash
aws sts get-caller-identity
aws iam list-open-id-connect-providers
aws iam create-open-id-connect-provider --url https://token.actions.githubusercontent.com --client-id-list sts.amazonaws.com
aws iam create-role --role-name NorthstarGitHubActionsRole --assume-role-policy-document file://04-automated-delivery/trust-policy.json
aws iam put-role-policy --role-name NorthstarGitHubActionsRole --policy-name NorthstarECRPublishPolicy --policy-document file://04-automated-delivery/ecr-permissions-policy.json
aws ecr create-repository --repository-name northstar-flask --image-tag-mutability IMMUTABLE --region us-east-1
aws cloudtrail lookup-events --lookup-attributes AttributeKey=EventName,AttributeValue=AssumeRoleWithWebIdentity --region us-east-1 --max-results 5
aws ecr describe-images --repository-name northstar-flask --region us-east-1
```
OIDC exchanges a GitHub identity token for temporary AWS credentials. The trust policy controls who can assume the role; the permission policy controls actions after assumption. The actual CloudTrail subject included immutable owner and repository IDs: `repo:Sirhurryup@30144071/SirhurryUp-cloud-engineering-accelerator@1447296217:ref:refs/heads/main`. Matching this exact subject fixed AccessDenied without wildcard expansion. ECR authentication requires GetAuthorizationToken on `*`; repository actions are scoped. Publishing needed BatchGetImage as well as upload actions after a manifest HEAD 403. Pull role permits BatchGetImage, GetDownloadUrlForLayer and BatchCheckLayerAvailability, not uploads.

### EC2 and runtime
```bash
# EC2 Session Manager shell
sudo dnf install -y docker
sudo systemctl enable --now docker
aws sts get-caller-identity
aws ecr get-login-password --region us-east-1 | sudo docker login --username AWS --password-stdin 560450144373.dkr.ecr.us-east-1.amazonaws.com
sudo docker ps
curl -i http://localhost:8000/health
curl -i http://localhost:8000/
```
SSM requires an agent, suitable IAM credentials and network access. We confirmed AmazonSSMManagedInstanceCore, unrestricted egress, public IP and IGW route. Registration succeeded after reboot; exact underlying cause was not established. An instance profile carries the EC2 role. Local Mac STS identity is different from EC2 identity. The deployment role was attached via a dedicated instance profile, preserving shared roles. The script had to be created in `/home/ssm-user`, not the initial unwritable working directory. `bash -n` checks syntax, `set -euo pipefail` catches common shell failures, and `${1:?...}` requires a release argument.

### Release evidence
| Release | Commit tag | Digest |
|---|---|---|
| v1 | 3c57d48ffb529f44353e5362a674932ffeafbeb9 | sha256:3ee2248a26a61d249ce23fa1746118ab3e560837a5a0b6f462ceddff0124ec77 |
| v2 | c94ebf1c1ed70a110e7387281f835fa1c3473067 | sha256:11465da57541f3b635300fbe83bb9e13df830d6734916a93289948de9daa0afc |

Manual v1, v2 and rollback returned HTTP 200. Scripted v2 and v1 rollback returned healthy JSON and the expected home response. Connection reset and empty reply during startup were recovered by curl retries. The exact startup cause was not independently proven. Docker warned of unencrypted temporary token storage. Script pulls before removing the existing container but does not automatically restore it on failure.

### Security remediation (Dec 1)
Five consecutive failed security-stage workflows preceded the successful Alpine build: two action-reference errors and three actual scan failures. Initial Debian image had 54 OS and two Python HIGH findings; apt upgrade removed one OS finding, setuptools upgrade removed two vendored Python findings, and Alpine with apk upgrade passed the unchanged HIGH/CRITICAL gate. Zero reported findings at scan time is not proof of zero vulnerabilities. Floating base image and upgrades limit reproducibility. See existing Dec 1 study guides for detailed CI history.

### Cleanup and Git
EC2 terminated; ECR force-deleted; dedicated EC2 profile and role removed; GitHub role absent; OIDC list empty; two existing 8 GiB volumes remain in use. No additional volumes should be deleted. Five AWS workflow steps now depend on `vars.AWS_PUBLISH_ENABLED == 'true'`; CI remains intended to run without AWS. Recreate resources before enabling publishing. Immutable tags may reject a rerun publishing the same tag. Final workflow result remains pending. Git stage only intended files; inspect `git diff --cached`, compare incoming/outgoing commits after fetch, push and verify clean.

### Retrieval questions and answer key
1. CI vs continuous delivery? CI integrates and tests changes; delivery keeps artifacts deployable with human release control. Continuous deployment releases automatically.
2. Why use OIDC? Short-lived credentials rather than stored AWS keys.
3. Trust vs permissions? Who assumes a role vs what it may do.
4. How diagnose subject mismatch? CloudTrail actual AssumeRoleWithWebIdentity event, then exact trust match.
5. Why separate roles? Limit blast radius and distinguish publish from pull.
6. Why token resource `*`? ECR GetAuthorizationToken does not support repository-level scope.
7. Why immutable tags? Prevent replacement of a release tag; enable traceability.
8. Tag vs digest? Tag is a label; digest identifies content.
9. Why SSM? Management without inbound SSH; requires agent, IAM and connectivity.
10. Role vs profile? Role grants permissions; instance profile exposes role to EC2.
11. Why local STS differs? Mac uses sandbox assumed role; EC2 uses instance credentials.
12. Why test health after docker ps? Running process does not prove HTTP service readiness.
13. Why retries? Tolerate transient startup failures; bounded retries still fail persistent faults.
14. Why pull before remove? Avoid stopping current service if artifact retrieval fails.
15. How rollback? Redeploy prior SHA, then verify image and endpoints.
16. Why not zero downtime? Single container is removed before replacement.
17. Why gate publishing? Avoid attempts to use deleted sandbox resources while preserving CI.
18. Why avoid git add .? Prevent unrelated or sensitive files from being staged.
19. Why clean up? Avoid unnecessary cost and lingering privileges.
20. What is not proven? Production scale, automatic rollback, integrated deployment stage, final post-cleanup CI success.

### Continuity checkpoint — 2026-12-02
Independent: Git targeted staging and diff review (remote divergence check missed on one attempt), curl HTTP validation, distinction between delivery and deployment. Guided: OIDC, CloudTrail, ECR policies, EC2 profile, deployment script and cleanup. Reinforce AWS CLI command recall, local vs remote shell, Git cached options, shell working directories. Next: final documentation commit and verify CI; resume established Project 05 curriculum, not a replacement curriculum.
