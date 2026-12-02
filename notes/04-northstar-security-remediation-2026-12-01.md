# Northstar Automated Delivery — Security Remediation

SirhurryUp Eight-Week Cloud Engineering Accelerator | Project 04 | December 1, 2026

## Mission and outcome
Build a continuous delivery pipeline that builds, tests and scans an image before publishing, retaining human approval for production deployment. CI security milestone passed; AWS delivery remains pending.

## Evidence and troubleshooting history

| Run | Commit | Result |
|---|---|---|
| 7 | 68902b3 | Trivy action reference failed to resolve |
| 8 | f55aec1 | Version reference still missing v prefix |
| 9 | 1514e65 | Scanner executed; 54 Debian and 2 Python HIGH findings |
| 10 | 7c016ed | OS upgrades; 53 Debian and 2 Python HIGH findings |
| 11 | d3c768d | setuptools upgrade; 53 Debian and 0 Python HIGH findings |
| 12 | addd2a3 | Alpine alternative; zero reported HIGH/CRITICAL findings; passed in 40 seconds |

Initial action reference was incorrectly supplied during guided instruction. Corrected to aquasecurity/trivy-action@v0.36.0. Scanner reported version 0.70.0; a newer version notice was informational. Remaining Debian findings had no listed fixed version. The Python findings were vendored jaraco.context and wheel within setuptools, not the already-clean top-level wheel. Upgrading setuptools to 84.2.1 resolved both. Alpine 3.24.4 passed the build, health and scan gates. The count is package findings, not necessarily distinct CVEs.

## Final Dockerfile

```dockerfile
FROM python:3.11-alpine
RUN apk upgrade --no-cache
WORKDIR /app
COPY requirements.txt .
RUN python -m pip install --no-cache-dir --upgrade setuptools
RUN pip install --no-cache-dir -r requirements.txt
COPY app/ ./app/
EXPOSE 8000
CMD ["gunicorn", "--bind", "0.0.0.0:8000", "--workers", "2", "app.app:app"]
```

## Security gate (.github/workflows/04-ci.yml)

```yaml
- name: Scan Docker image
  uses: aquasecurity/trivy-action@v0.36.0
  with:
    image-ref: 'northstar-flask:ci'
    format: 'table'
    exit-code: '1'
    severity: 'HIGH,CRITICAL'
```

The gate was not weakened. Zero findings refers to the configured severity filter and scan time, not proof of absolute security. Alpine uses musl rather than glibc; compatibility was demonstrated for this application's health check, not every workload. Floating base tags and unpinned setuptools upgrades limit reproducibility; consider pinning verified versions/digests and establishing update procedures later.

## Knowledge checks and answer key

1. Does a successful Docker build prove runtime health? No; run the container and test it.
2. Does runtime health prove security? No; scan dependencies and OS packages.
3. Why did Trivy exit 1? The configured severity policy detected blocking findings, not a scanner malfunction in runs 9–11.
4. Why did apt upgrades not resolve all Debian findings? The remaining findings had no fixed version listed in the report.
5. Why upgrade setuptools rather than top-level wheel? The vulnerable copies were bundled inside setuptools.
6. Why test Alpine? A different package ecosystem may avoid affected packages; compatibility and security must be verified.
7. Does zero reported HIGH/CRITICAL mean zero vulnerabilities? No; lower severities and unknown issues may remain.
8. Should ECR publishing bypass a failed scan? No; publishing must depend on a successful security gate.
9. Why retain manual production approval? The business requirement is continuous delivery, not automatic production deployment.

## Continuity checkpoint

Independent competency demonstrated: targeted Git staging, committing, pushing and clean-tree verification; interpreting policy failure versus scanner failure; recognizing that failed security checks should block publishing. Preflight and staged-diff checks were not consistently evidenced. Guided implementation: Trivy configuration, OS package remediation, setuptools upgrade and Alpine migration. Reinforce package ecosystems, vendored dependencies, severity filtering and reproducible builds.

Cleanup: no Project 04 AWS resources provisioned; hosted runners ephemeral; workflow removes test container; last reported local status clean. No destructive cleanup required.

Exact next step: verify sandbox AWS identity and inspect existing IAM OIDC provider before creating anything. Use short-lived GitHub OIDC credentials, repository/branch-restricted trust, least-privilege ECR permissions, and publish only after the scan passes. Then implement manually authorized EC2 deployment, health validation and rollback. Reserve cleanup time and avoid deleting shared resources. No AWS delivery or rollback has been demonstrated yet.

December 2 proposed timebox: 60 minutes for remaining implementation (estimate, not guarantee); 60 minutes for documentation, Medium and LinkedIn drafts. Do not rush security or rollback verification to meet the timebox.

Portfolio narrative: six red runs, action-reference troubleshooting, measured remediation, controlled base-image experiment, green pipeline with unchanged policy. Do not claim production deployment until demonstrated.
