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

Para provisionar EKS, RDS, ElastiCache, DynamoDB, SQS e instalar as aplicações com KEDA, consulte [infra/README.md](infra/README.md).

## Publicar as cinco imagens no Amazon ECR pelo AWS Academy

O [script de publicação](local/publish-ecr.ps1) usa a AWS CLI em um contêiner e monta o arquivo de credenciais somente para leitura. Ele identifica a conta ativa, compila os cinco serviços com Docker Compose, autentica o Docker no ECR e cria os repositórios privados que faltarem. Por padrão, publica em `us-east-1` com a mesma tag de data e hora (`yyyyMMdd-HHmmss`) para todos os serviços.

### Preparar e publicar

Com o laboratório ativo, salve o perfil `[default]` de **AWS Details → AWS CLI** em `%USERPROFILE%\.aws\credentials`, incluindo o token de sessão. Mantenha o arquivo fora do repositório. Renove as credenciais quando a sessão expirar.

Com o Docker Desktop ativo, execute na raiz do projeto em PowerShell

```powershell
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\local\publish-ecr.ps1
```

Se o Windows salvou o arquivo como `credentials.txt`, use este comando no lugar do anterior

```powershell
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\local\publish-ecr.ps1 -CredentialsFile "$HOME\.aws\credentials.txt"
```

Use `-SkipBuild` apenas se as imagens locais `togglemaster-<serviço>:latest` já estiverem atualizadas. Para escolher outra região ou tag, passe `-Region` ou `-Tag`. Reutilizar uma tag pode substituir a referência anterior em repositórios com tags mutáveis.

### Conferir a publicação

Após cada envio, o script consulta a tag no ECR e imprime a URI da imagem e o digest `sha256`. Ao final, confira se há uma confirmação para cada serviço. O Terraform consulta esses repositórios na mesma conta e região. O Helm combina as URLs com a tag definida em `image_tag` em `infra/platform/terraform.tfvars`. Atualize essa variável ao trocar de versão.

Para verificar a publicação já realizada sem executar outro envio, abra os [repositórios privados do ECR em us-east-1](https://us-east-1.console.aws.amazon.com/ecr/private-registry/repositories?region=us-east-1) e procure a tag `20261221-171116` em `auth-service`, `flag-service`, `targeting-service`, `evaluation-service` e `analytics-service`.
