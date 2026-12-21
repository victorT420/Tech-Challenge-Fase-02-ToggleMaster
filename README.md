# ToggleMaster local

Na raiz do projeto, com Docker Compose v2 ou superior e contêineres Linux, execute

```powershell
docker compose up -d --build --wait
docker compose ps
```

O primeiro build exige internet para baixar imagens e dependências. Não é necessário instalar Go, Python ou configurar credenciais AWS no host.

| Serviço | URL local | Dados |
| --- | --- | --- |
| auth-service | http://localhost:8001/health | PostgreSQL em postgres-auth, banco auth |
| flag-service | http://localhost:8002/health | PostgreSQL em postgres-config, banco flags |
| targeting-service | http://localhost:8003/health | PostgreSQL em postgres-config, banco targeting |
| evaluation-service | http://localhost:8004/health | Redis com cache de 30 segundos |
| analytics-service | http://localhost:8005/health | DynamoDB Local, tabela ToggleMasterAnalytics |

Os cinco serviços e os quatro bancos usam a rede interna do Compose. Um décimo contêiner executa o ElasticMQ para emular o SQS. Somente as portas das aplicações ficam disponíveis no host, em loopback. Os scripts SQL inicializam volumes novos. O analytics cria a fila e a tabela quando `INIT_LOCAL_AWS=1`.

A chave de serviço `tm_key_local` e a chave mestra padrão `admin-local` são exclusivas deste ambiente de desenvolvimento. Para alterar a chave mestra, defina `MASTER_KEY` antes de subir o Compose.

## Teste de integração

No PowerShell, execute

```powershell
Get-Content -Raw local/smoke.py | docker compose exec -T analytics-service python -
```

No Bash, execute

```bash
docker compose exec -T analytics-service python - < local/smoke.py
```

O teste cria uma flag ativa e uma regra de 0%, verifica duas respostas negativas e aguarda a persistência do evento no DynamoDB. Uma linha iniciada por `OK` confirma o fluxo. A regra e a flag são removidas ao final. Os eventos ficam disponíveis para inspeção.

Para conferir o cache e acompanhar o processamento, execute

```powershell
docker compose logs --tail 30 evaluation-service analytics-service
```

Para encerrar preservando os dados do PostgreSQL e do DynamoDB, execute `docker compose down`. A fila local é temporária.

## AWS e Kubernetes

Para provisionar EKS, ECR, RDS, ElastiCache, DynamoDB, SQS e instalar as aplicações com KEDA, consulte [infra/README.md](infra/README.md).
