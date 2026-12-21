#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
state_dir="$root/infra/aws"
region="$(terraform -chdir="$state_dir" output -raw region)"
repositories="$(terraform -chdir="$state_dir" output -json ecr_repositories)"
tag="${IMAGE_TAG:-latest}"
registry="$(jq -er '.auth | split("/")[0]' <<< "$repositories")"

aws ecr get-login-password --region "$region" | docker login --username AWS --password-stdin "$registry"
for service in auth flag targeting evaluation analytics; do
  repository="$(jq -er --arg service "$service" '.[$service]' <<< "$repositories")"
  docker build --platform linux/amd64 -t "$repository:$tag" "$root/$service-service"
  docker push "$repository:$tag"
done
