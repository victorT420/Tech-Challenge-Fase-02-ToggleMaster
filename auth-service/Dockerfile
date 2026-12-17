FROM golang:1.25-alpine AS build
WORKDIR /src
# O ZIP declara o pacote stdlib como módulo separado e não inclui go.sum.
COPY go.mod ./
RUN sed -i '/pgx\/v4\/stdlib /d' go.mod && go mod download
COPY *.go ./
# Corrigir imports apenas na cópia do estágio de compilação.
RUN sed -i '/"crypto\/sha256"/d; /"encoding\/hex"/d' handlers.go && \
    sed -i '/"fmt"/d' key.go main.go && \
    sed -i 's|"github.com/jackc/pgx/v4/stdlib"|_ "github.com/jackc/pgx/v4/stdlib"|' main.go && \
    CGO_ENABLED=0 go build -mod=mod -trimpath -ldflags="-s -w" -o /service .

FROM alpine:3.22
COPY --from=build /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/ca-certificates.crt
COPY --from=build /service /service
USER 10001:10001
EXPOSE 8001
HEALTHCHECK --interval=5s --timeout=3s --retries=12 CMD wget -qO- http://127.0.0.1:${PORT:-8001}/health || exit 1
ENTRYPOINT ["/service"]
