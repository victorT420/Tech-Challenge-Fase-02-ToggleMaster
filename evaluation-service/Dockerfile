FROM golang:1.25-alpine AS build
WORKDIR /src
# O go.sum original é uma cópia do go.mod. Gerar os hashes no build.
COPY go.mod ./
RUN go mod download
COPY *.go ./
# Corrigir o import e permitir o endpoint SQS local somente na imagem.
RUN sed -i 's/"context"/"os"/' evaluator.go && \
    sed -i 's|sess, err := session.NewSession(\&aws.Config{Region: aws.String(awsRegion)})|cfg := aws.NewConfig().WithRegion(awsRegion)\n        if url := os.Getenv("AWS_ENDPOINT_URL_SQS"); url != "" { cfg.WithEndpoint(url) }\n        sess, err := session.NewSession(cfg)|' main.go && \
    CGO_ENABLED=0 go build -mod=mod -trimpath -ldflags="-s -w" -o /service .

FROM alpine:3.22
COPY --from=build /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/ca-certificates.crt
COPY --from=build /service /service
USER 10001:10001
EXPOSE 8004
HEALTHCHECK --interval=5s --timeout=3s --retries=12 CMD wget -qO- http://127.0.0.1:${PORT:-8004}/health || exit 1
ENTRYPOINT ["/service"]
