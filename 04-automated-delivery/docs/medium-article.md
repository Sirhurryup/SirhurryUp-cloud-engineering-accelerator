# A Green Pipeline Is Not Enough: Building Secure Container Delivery on AWS

*Project 04 — SirhurryUp Eight-Week Cloud Engineering Accelerator*

I wanted to move beyond getting a Docker container to run. I wanted to understand how an application moves from a Git commit to a verified release, and how an engineer recovers when that release needs to be reversed.

I reused the Flask application from Project 03 and built a GitHub Actions workflow around it. The first challenge was not AWS. It was readiness. My container was running, but the HTTP request failed. Adding bounded retries and failure diagnostics allowed the workflow to recover from a transient connection reset. Running and ready are not synonymous.

## I refused to weaken the security gate

The initial container scan reported 56 HIGH-severity findings. Two earlier workflow failures were caused by incorrect Trivy action references. Updating the operating-system packages removed one finding, and upgrading setuptools resolved two vendored Python findings. The remaining Debian findings led me to test an Alpine base image. The build and health test passed, and Trivy reported no HIGH or CRITICAL findings at that scan. That is a point-in-time result, not a guarantee of security.

## Authentication was another engineering problem

I used GitHub OIDC instead of storing AWS access keys. The first role assumption failed. CloudTrail exposed the actual subject, including immutable owner and repository IDs. Matching the observed subject precisely fixed the trust policy. Later, ECR returned a manifest authorization error after image layers uploaded. Adding the required BatchGetImage permission resolved it without granting broad repository access.

## A release is an artifact, not a branch

I published two images tagged with their Git commit SHAs in an immutable ECR repository. A dedicated EC2 role could pull images but not publish them. Session Manager provided access without SSH. I deployed v1, changed the home response for v2, verified both endpoints, then restored v1. I subsequently automated the same sequence with a Bash script and tested both directions. The script recovered from transient startup errors and returned the expected application response.

## What I would improve

This was a lab, not a production-grade deployment platform. Container replacement introduces downtime, rollback is human-initiated, Docker warned about credential storage, and deployment is not integrated into the GitHub Actions workflow. I would improve artifact pinning, credential handling, automated recovery and release orchestration next.

I terminated the deployment instance, removed the repository and project IAM resources, and preserved existing lab infrastructure. AWS publishing is now gated by a repository variable so CI can operate independently of the sandbox. The final post-cleanup run still needs verification.

My biggest takeaway: a green build is only one checkpoint. Reliable delivery depends on the ability to identify, authorize, validate and recover a release.

Repository: https://github.com/Sirhurryup/SirhurryUp-cloud-engineering-accelerator/tree/main/04-automated-delivery
