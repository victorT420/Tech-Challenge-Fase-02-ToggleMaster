mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
}

override_data {
  target = data.aws_availability_zones.available
  values = { names = ["us-east-1a", "us-east-1b"] }
}

run "architecture" {
  command = plan

  variables {
    cluster_api_cidrs = ["192.0.2.1/32"]
    db_password       = "example-test-password-123"
  }

  assert {
    condition = toset(keys(output.ecr_repositories)) == toset(["auth", "flag", "targeting", "evaluation", "analytics"]) && alltrue([
      for key, repo in data.aws_ecr_repository.service : repo.name == "${key}-service"
    ])
    error_message = "O ECR deve usar os cinco nomes publicados pelo script PowerShell, sem prefixo."
  }
  assert {
    condition     = length(aws_db_instance.postgres) == 3
    error_message = "A infraestrutura deve possuir três bancos PostgreSQL."
  }
  assert {
    condition     = aws_dynamodb_table.analytics.hash_key == "event_id" && aws_dynamodb_table.analytics.billing_mode == "PAY_PER_REQUEST"
    error_message = "A tabela de analytics deve usar event_id como chave."
  }
  assert {
    condition     = !aws_sqs_queue.events.fifo_queue && aws_sqs_queue.events.visibility_timeout_seconds > aws_sqs_queue.events.receive_wait_time_seconds
    error_message = "A fila deve ser Standard e seu timeout deve superar o long polling."
  }
  assert {
    condition     = alltrue([for db in aws_db_instance.postgres : !db.publicly_accessible && db.storage_encrypted])
    error_message = "Os bancos devem ser privados e criptografados."
  }
  assert {
    condition     = length(aws_iam_role.workload) == 3 && aws_launch_template.node.metadata_options[0].http_put_response_hop_limit == 1
    error_message = "As workloads devem usar IRSA e os pods não devem acessar IMDS diretamente."
  }
}
