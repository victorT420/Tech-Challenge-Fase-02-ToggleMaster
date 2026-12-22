# AWS pessoal: Terraform, EKS e KEDA

Esta configuração é uma demonstração de infraestrutura, **não um ambiente pronto para produção**. O apply cria recursos cobrados continuamente: EKS, EC2, três instâncias RDS, ElastiCache, NLB, armazenamento e outros serviços. Consulte os preços e as cotas da região antes de executar. Nenhum recurso é criado por apenas ler este documento.

O diretório `aws` cria uma VPC, EKS com dois nós públicos, dados em sub-redes privadas, três bancos PostgreSQL independentes, Redis, a tabela `ToggleMasterAnalytics` (chave `event_id`) e uma fila SQS Standard. O diretório `platform` instala Metrics Server, NGINX Ingress Controller da F5 (NGINX Open Source), KEDA e as aplicações no namespace `togglemaster`. O chart do NGINX cria um Service do tipo LoadBalancer no namespace `nginx-ingress`. O controlador AWS do EKS provisiona o NLB com as origens permitidas em `ingress_cidrs`. O proxy não precisa de permissões AWS. Evaluation, analytics e o operador KEDA usam IRSA com permissões específicas; não há chaves AWS estáticas nos pods.

A criação do NLB usa o controlador AWS legado do EKS, que a AWS recomenda substituir pelo AWS Load Balancer Controller. O chart oficial `nginx-ingress` 2.9.2 usa a classe `nginx` e aceita regras sem host para permitir acesso pelo endereço do NLB. Verifique se a classe já existe antes da instalação com `kubectl get ingressclass`.

## Pré-requisitos e segurança

Instale Terraform >= 1.5, AWS CLI v2, Docker com BuildKit, `jq`, `kubectl` recente e Helm 3. Use uma identidade AWS com permissões para provisionar EKS, IAM, VPC, EC2, ECR, RDS, ElastiCache, SQS e DynamoDB. A identidade que cria o EKS recebe acesso administrativo ao cluster; use a mesma identidade nas etapas seguintes. Exporte credenciais AWS no ambiente ou use um perfil configurado; **não as coloque em arquivos Terraform nem as envie no chat**.

O state local contém senhas e outros dados sensíveis em texto claro, inclusive valores de Secrets Helm. Proteja os arquivos e seus backups; para colaboração, configure um backend remoto com criptografia e controle de acesso nos dois diretórios. `sensitive` e base64 **não são criptografia**. Os Secrets do Kubernetes exigem controles de RBAC e proteção de etcd apropriados.

O NLB aceita HTTP sem TLS e os CIDRs limitam a origem. Não envie chaves reais pela internet: configure TLS e um domínio antes de usar externamente, ou utilize uma rede confiável e túnel seguro. O Redis desta demonstração também não usa TLS/autenticação; os dados trafegam na VPC privada. RDS usa TLS (`sslmode=require`), mas não verifica a identidade do servidor; para produção configure `verify-full` e o certificado CA da AWS. Os bancos são single-AZ e `terraform destroy` os remove sem snapshot final; providencie backups e proteção contra exclusão para dados importantes.

## 1. Conferir as imagens no ECR

O Terraform consulta os cinco repositórios existentes na conta e região configuradas. Verifique se a tag `20261221-171116` está disponível em `auth-service`, `flag-service`, `targeting-service`, `evaluation-service` e `analytics-service`. Se as imagens já estiverem lá, pule a publicação. Uma publicação feita no AWS Academy não aparece automaticamente em uma conta pessoal.

Para publicar uma nova versão, siga as [instruções do PowerShell](../README.md) e execute na raiz do projeto com as credenciais da conta de destino.

```powershell
.\local\publish-ecr.ps1 -Region us-east-1
```

O script cria os repositórios ausentes e imprime a tag usada. Para implantar outra versão, defina `image_tag` em `infra/platform/terraform.tfvars` com a tag comum aos cinco serviços. O Terraform consulta os nomes dos repositórios, sem verificar a existência da tag.

## 2. Criar os recursos AWS

No Bash, a partir da raiz do projeto, edite `infra/aws/terraform.tfvars` e substitua o CIDR de exemplo pelo seu IP público autorizado. O arquivo não deve conter senhas. Há um modelo versionável em `infra/aws/terraform.tfvars.example` caso precise recriá-lo. Os arquivos `.tfvars` locais são ignorados pelo Git.

```bash
export AWS_REGION=us-east-1
read -rs -p "Senha RDS (16+ caracteres): " TF_VAR_db_password; echo
export TF_VAR_db_password

terraform -chdir=infra/aws init
terraform -chdir=infra/aws plan
terraform -chdir=infra/aws apply
```

O IP de exemplo não permite acesso: substitua-o pelo IP público efetivo antes do apply. Se alterar a região no `.tfvars`, ajuste também `AWS_REGION` no shell. Use uma senha compatível com a validação em `aws/variables.tf`. Os três bancos compartilham usuário e senha nesta demonstração. O plano pode demorar vários minutos. Guarde o state; para visualizar os endpoints e nomes após a criação:

```bash
terraform -chdir=infra/aws output
```

As URLs completas dos bancos são sensíveis e são utilizadas automaticamente pela segunda etapa. A tabela DynamoDB tem nome fixo; se já existir na região/conta, importe-a ou escolha outro ambiente antes do apply.

## 3. Instalar componentes e aplicações

Edite `infra/platform/terraform.tfvars` e substitua o CIDR de exemplo pelo IP público autorizado a acessar a aplicação. O modelo versionável está em `infra/platform/terraform.tfvars.example`.

```bash
aws eks update-kubeconfig --region "$AWS_REGION" --name "$(terraform -chdir=infra/aws output -raw cluster_name)"
read -rs -p "Chave mestra (24+ caracteres): " TF_VAR_master_key; echo
read -rs -p "Chave interna do evaluation (24+ caracteres): " TF_VAR_service_api_key; echo
export TF_VAR_master_key TF_VAR_service_api_key

terraform -chdir=infra/platform init
terraform -chdir=infra/platform plan
terraform -chdir=infra/platform apply
```

Use chaves aleatórias distintas. O state da primeira etapa precisa estar em `infra/aws/terraform.tfstate`; para outro caminho, defina `TF_VAR_aws_state_path` com o caminho absoluto. Jobs executam os scripts SQL e registram a chave interna do evaluation no auth. Os pods de banco aguardam o esquema; erros nos Jobs podem ser vistos com `kubectl -n togglemaster get jobs` e `kubectl -n togglemaster logs job/NOME`. A troca da chave interna cria uma nova entrada no banco; revogue a chave anterior no banco de autenticação quando fizer a rotação.

```bash
kubectl -n togglemaster get deployments,pods,jobs,services,ingress,hpa,scaledobjects
kubectl -n keda logs deploy/keda-operator
kubectl -n togglemaster describe ingress togglemaster
kubectl -n nginx-ingress get svc nginx-ingress-controller
NLB=$(kubectl -n nginx-ingress get svc nginx-ingress-controller -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
curl -fsS "http://$NLB/auth/health"
```

Aguarde o hostname do NLB e a propagação do DNS antes do teste. De um IP autorizado, a resposta esperada é `{"status":"ok"}`. O Ingress remove o prefixo `/auth/` ao encaminhar para o auth-service, inclusive em `/auth/validate` e `/auth/admin/keys`. Os caminhos `/flags`, `/rules` e `/evaluate` chegam intactos aos respectivos serviços. O analytics permanece interno.

**Migração de Envoy Gateway** — Planeje uma janela de manutenção. O novo NLB terá outro hostname e pode haver cobrança pelos dois durante a transição. Antes do apply, registre o NLB antigo. Se o ambiente já usa Envoy, remova o Gateway com `kubectl -n togglemaster delete gateway.gateway.networking.k8s.io togglemaster` enquanto o controlador antigo ainda está ativo para que ele consiga liberar o Service. Essa ação interrompe o acesso externo. Confira a remoção do NLB antigo na AWS e atualize o DNS após validar o novo endereço.

Para testar sem cluster, use Helm 3, Bash e [yq v4](https://github.com/mikefarah/yq) e execute `bash infra/platform/tests/ingress.sh`. O teste baixa o chart oficial do NGINX. Para executar offline, defina `NGINX_CHART` com o caminho do arquivo `nginx-ingress-2.9.2.tgz` local.

O HPA do evaluation usa CPU média de 70%, de 1 a 5 réplicas. O KEDA consulta mensagens visíveis e em processamento no SQS a cada 30 segundos, com alvo de 10 mensagens por réplica, escalando o analytics de 0 a 5 e aguardando 300 segundos sem atividade antes de chegar a zero. O número efetivo de pods depende da capacidade dos nós; o node group não instala Cluster Autoscaler. A fila Standard é *at-least-once*: falhas e encerramento de pods podem gerar duplicatas, pois o código atual gera um novo `event_id` para cada processamento. As sondas `/health` verificam apenas o processo HTTP, não a saúde do worker.

## 4. Limpeza

Remova primeiro o Helm e o NLB, depois a infraestrutura:

```bash
terraform -chdir=infra/platform destroy
```

Confirme com `kubectl` que o Service gerenciado foi removido e, no console AWS, que o NLB foi removido antes de executar `terraform -chdir=infra/aws destroy`. CRDs instalados pelo Helm podem permanecer no cluster. A operação apaga os dados dos bancos, cache, fila e tabela. Os repositórios consultados e suas imagens ficam fora do ciclo de vida do Terraform. Confirme no console que os demais recursos foram removidos para evitar cobranças.
