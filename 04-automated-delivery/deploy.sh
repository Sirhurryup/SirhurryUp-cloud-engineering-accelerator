#!/usr/bin/env bash

set -euo pipefail

IMAGE_TAG="${1:?Provide a release commit SHA}"
REGISTRY="560450144373.dkr.ecr.us-east-1.amazonaws.com"
IMAGE="$REGISTRY/northstar-flask:$IMAGE_TAG"

# Authenticate and retrieve the requested release.
aws ecr get-login-password --region us-east-1 |
    sudo docker login --username AWS --password-stdin "$REGISTRY"

sudo docker pull "$IMAGE"

# Replace the existing application container.
if sudo docker container inspect northstar-delivery >/dev/null 2>&1; then
    sudo docker rm -f northstar-delivery
fi

sudo docker run -d \
    --name northstar-delivery \
    --restart unless-stopped \
    -p 127.0.0.1:8000:8000 \
    "$IMAGE"

# Validate application health.
curl -fsS --retry 5 --retry-delay 2 \
    --retry-all-errors http://localhost:8000/health

echo
echo "Deployment successful: $IMAGE_TAG"