#!/usr/bin/env bash
set -euo pipefail

platform="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
app=$(helm template togglemaster "$platform/chart" \
  --set images.auth=example/auth --set images.flag=example/flag \
  --set images.targeting=example/targeting --set images.evaluation=example/evaluation \
  --set images.analytics=example/analytics --set imageTag=test \
  --set roles.evaluation=arn:example --set roles.analytics=arn:example \
  --set secrets.databaseUrls.auth=auth --set secrets.databaseUrls.flag=flag \
  --set secrets.databaseUrls.targeting=targeting \
  --set secrets.masterKey=test --set secrets.serviceKey=test \
  --set schemas.auth=test --set schemas.flag=test --set schemas.targeting=test)

ingress=$(yq 'select(.kind == "Ingress")' <<<"$app")
yq -e '.spec.ingressClassName == "nginx" and
  .metadata.annotations."nginx.org/rewrites" == "serviceName=auth-service rewrite=/" and
  (.spec.rules | length) == 1 and .spec.rules[0].host == null' <<<"$ingress" >/dev/null

routes=$(yq -r '.spec.rules[].http.paths[] |
  [.path, .pathType, .backend.service.name, .backend.service.port.number] | join(" ")' <<<"$ingress")
diff -u - <(sort <<<"$routes") <<'EOF'
/auth/ Prefix auth-service 8001
/evaluate Prefix evaluation-service 8004
/flags Prefix flag-service 8002
/rules Prefix targeting-service 8003
EOF
services=$(yq -r 'select(.kind == "Service" and .spec.type == "ClusterIP") |
  [.metadata.name, .spec.ports[0].port] | join(" ")' <<<"$app")
while read -r path type name port; do
  grep -Fxq "$name $port" <<<"$services" || { echo "Missing backend for $path"; exit 1; }
done <<<"$routes"

helm template nginx-ingress "${NGINX_CHART:-https://helm.nginx.com/stable/nginx-ingress-2.9.2.tgz}" \
  -f "$platform/nginx-values.yaml" --set 'controller.service.loadBalancerSourceRanges[0]=192.0.2.1/32' |
  yq -e 'select(.kind == "Service" and .metadata.name == "nginx-ingress-controller") |
    .spec.type == "LoadBalancer" and
    .metadata.annotations."service.beta.kubernetes.io/aws-load-balancer-type" == "nlb" and
    .spec.loadBalancerSourceRanges[0] == "192.0.2.1/32" and
    (.spec.ports | length) == 1 and .spec.ports[0].port == 80' >/dev/null
echo "Ingress routes, services and NLB: OK"
