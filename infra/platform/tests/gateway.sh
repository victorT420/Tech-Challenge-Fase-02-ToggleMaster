#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
egctl="${EGCTL:-egctl}"

helm template togglemaster "$root/infra/platform/chart" \
  --show-only templates/gateway.yaml --show-only templates/workloads.yaml \
  --set 'gatewaySourceRanges[0]=192.0.2.1/32' \
  --set images.auth=example/auth --set images.flag=example/flag \
  --set images.targeting=example/targeting --set images.evaluation=example/evaluation \
  --set images.analytics=example/analytics --set imageTag=test \
  --set roles.evaluation=arn:example --set roles.analytics=arn:example \
  --set secrets.databaseUrls.auth=auth --set secrets.databaseUrls.flag=flag \
  --set secrets.databaseUrls.targeting=targeting \
  --set secrets.masterKey=test --set secrets.serviceKey=test \
  --set schemas.auth=test --set schemas.flag=test --set schemas.targeting=test |
  "$egctl" x translate --from gateway-api --to gateway-api,xds \
    --add-missing-resources -o json -f - |
  jq -e '
    ([.httpRoutes[0].spec.rules[] |
      [.matches[0].path.value, .backendRefs[0].name, .backendRefs[0].port]] ==
      [["/auth", "auth-service", 8001], ["/flags", "flag-service", 8002],
       ["/rules", "targeting-service", 8003], ["/evaluate", "evaluation-service", 8004]]) and
    ([.httpRoutes[0].status.parents[0].conditions[] |
      select(.type == "Accepted" or .type == "ResolvedRefs") | .status] == ["True", "True"]) and
    (.envoyProxiesForGateways[0].spec.provider.kubernetes.envoyService |
      .type == "LoadBalancer" and
      .annotations["service.beta.kubernetes.io/aws-load-balancer-type"] == "nlb" and
      .loadBalancerSourceRanges == ["192.0.2.1/32"]) and
    ([.. | objects | select(.match.pathSeparatedPrefix? == "/auth") |
      .route.regexRewrite | .pattern.regex == "^/auth\\/*" and .substitution == "/"] == [true]) and
    ([.. | objects | select(.match.pathSeparatedPrefix? == "/flags" or
                           .match.pathSeparatedPrefix? == "/rules" or
                           .match.pathSeparatedPrefix? == "/evaluate") |
      .route | has("regexRewrite")] == [false, false, false])
  ' >/dev/null

echo "Gateway routes and load balancer configuration: OK"
