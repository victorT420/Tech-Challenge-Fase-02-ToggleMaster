[CmdletBinding()]
param(
    [string]$Region = 'us-east-1',
    [string]$CredentialsFile = "$HOME\.aws\credentials",
    [ValidatePattern('^[a-zA-Z0-9_][a-zA-Z0-9_.-]{0,127}$')]
    [string]$Tag = (Get-Date -Format 'yyyyMMdd-HHmmss'),
    [switch]$SkipBuild
)

$ErrorActionPreference = 'Stop'
$services = 'auth-service','flag-service','targeting-service','evaluation-service','analytics-service'

function Invoke-DockerCommand {
    & docker @args
    if ($LASTEXITCODE -ne 0) { throw "Falha no Docker ($LASTEXITCODE)." }
}

function Invoke-AcademyCli {
    Invoke-DockerCommand run --rm --mount "type=bind,source=$CredentialsFile,target=/root/.aws/credentials,readonly" amazon/aws-cli:latest --region $Region --no-cli-pager @args
}

if (!(Test-Path -LiteralPath $CredentialsFile -PathType Leaf)) {
    throw "Salve o perfil [default] do AWS Academy em $CredentialsFile."
}
$CredentialsFile = (Resolve-Path -LiteralPath $CredentialsFile).Path
$account = Invoke-AcademyCli sts get-caller-identity --query Account --output text
if ($account -notmatch '^\d{12}$') { throw 'Conta AWS invalida.' }
$registry = "$account.dkr.ecr.$Region.amazonaws.com"
Write-Host "Destino: $registry | Tag: $Tag"
if (!$SkipBuild) {
    Invoke-DockerCommand compose -f "$PSScriptRoot/../docker-compose.yml" -p togglemaster build
}
$existing = (Invoke-AcademyCli ecr describe-repositories --output json | ConvertFrom-Json).repositories
$password = Invoke-AcademyCli ecr get-login-password
try {
    $password | docker login --username AWS --password-stdin $registry
    if ($LASTEXITCODE -ne 0) { throw 'Falha no login do ECR.' }
} finally {
    Remove-Variable password
}
foreach ($service in $services) {
    if ($existing.repositoryName -notcontains $service) {
        Invoke-AcademyCli ecr create-repository --repository-name $service --output json | Out-Null
    }
    $uri = "$registry/${service}:$Tag"
    Invoke-DockerCommand tag "togglemaster-${service}:latest" $uri
    Invoke-DockerCommand push $uri
    $digest = Invoke-AcademyCli ecr describe-images --repository-name $service --image-ids "imageTag=$Tag" --query 'imageDetails[0].imageDigest' --output text
    if ($digest -notmatch '^sha256:[a-f0-9]{64}$') { throw "Imagem nao confirmada: $uri" }
    Write-Output "$uri $digest"
}
