# Northstar Automated Delivery

### Project 04 | SirhurryUp Eight-Week Cloud Engineering Accelerator

![Northstar Automated Delivery](images/01-cover.png)

[Engineering Evidence](docs/evidence.md)

## Business Scenario

Northstar requires a repeatable, secure application delivery process that reduces manual engineering errors while retaining human control over production releases.

## Project Objectives

- Implement continuous integration using GitHub Actions.
- Automate Docker image builds and application health testing.
- Enforce container vulnerability scanning.
- Authenticate to AWS using OIDC instead of stored access keys.
- Publish immutable container images to Amazon ECR.
- Implement repeatable EC2 deployment and rollback.

## Technology Stack

| Technology | Responsibility |
|---|---|
| GitHub Actions | Continuous integration |
| Docker | Application containerization |
| Flask and Gunicorn | Application runtime |
| Trivy | Container security scanning |
| AWS IAM and OIDC | Temporary credentials and authorization |
| Amazon ECR | Container artifact storage |
| Amazon EC2 | Application hosting |
| AWS Systems Manager | Secure instance access |
| Bash | Deployment and rollback automation |

## Security Architecture

The pipeline uses temporary AWS credentials through GitHub OIDC federation. Separate IAM roles enforce distinct image publishing and retrieval permissions.

Container images must pass a HIGH and CRITICAL vulnerability security gate before publication.

EC2 management uses Session Manager rather than inbound SSH.

## Engineering Results

- Successfully automated container builds and health testing.
- Resolved 56 initially reported HIGH-severity vulnerability findings without weakening the security gate.
- Diagnosed OIDC authentication failures using AWS CloudTrail.
- Published two immutable container releases.
- Successfully deployed and validated both releases.
- Verified manual and scripted rollback.
- Removed project-specific AWS infrastructure after testing.

## Deployment Evidence

| Operation | Release | Result |
|---|---|---|
| Initial deployment | 3c57d48 | Passed |
| Release upgrade | c94ebf1 | Passed |
| Manual rollback | 3c57d48 | Passed |
| Scripted deployment | c94ebf1 | Passed |
| Scripted rollback | 3c57d48 | Passed |

Both application endpoints returned HTTP 200 during release validation.

## Known Limitations

- Deployment is scripted but manually initiated.
- Container replacement introduces brief downtime.
- Automatic rollback is not implemented.
- Docker credential storage requires further hardening.
- Dependency and base-image pinning can improve reproducibility.

## Infrastructure Lifecycle

Project-specific AWS resources were removed after successful validation. Existing shared lab infrastructure was preserved.

AWS publishing is disabled by default through the `AWS_PUBLISH_ENABLED` repository variable. Recreating the AWS resources and enabling this variable are required to resume publication.

## Engineering Takeaway

Reliable application delivery requires more than a successful build. It requires security validation, controlled permissions, immutable artifacts, runtime verification and a tested recovery mechanism.