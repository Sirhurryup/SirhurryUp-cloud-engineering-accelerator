Project 04 of my Eight-Week Cloud Engineering Accelerator: Northstar Automated Delivery.

This week I moved from running containers to building a repeatable, security-gated delivery process.

• GitHub Actions automated Docker builds, runtime health tests and Trivy scans.
• I resolved 56 initially reported HIGH-severity findings without lowering the security gate.
• AWS OIDC replaced stored access keys, and CloudTrail helped diagnose a failed role assumption.
• Separate IAM roles controlled ECR publishing and EC2 retrieval.
• Two immutable releases were published, deployed and rolled back using a reusable Bash script.

The most valuable lesson: a running container is not necessarily a healthy application, and a successful deployment is not enough without a verified recovery path.

This is a lab implementation with human-initiated deployment and rollback, not a zero-downtime production platform. Project-specific AWS resources were removed after testing.

GitHub: https://github.com/Sirhurryup/SirhurryUp-cloud-engineering-accelerator/tree/main/04-automated-delivery

#CloudEngineering #AWS #DevOps #Docker #GitHubActions #CloudSecurity #LearningInPublic
