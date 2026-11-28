# Publica WaxHub en Netlify: compila la web y la sube junto con el BFF.
#
#   .\tool\deploy.ps1            despliegue a producción
#   .\tool\deploy.ps1 -Preview   despliegue de prueba (URL temporal, sin coste)
#
# Requisitos: Flutter, Node y haber hecho `npx netlify-cli login` una vez.
param([switch]$Preview)

$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot -Parent)

Write-Host '1/3 Compilando la web...' -ForegroundColor Cyan
flutter build web --release
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host '2/3 Instalando dependencias del BFF...' -ForegroundColor Cyan
# `install` y no `ci`: no borra node_modules, así no falla si queda algún
# proceso de desarrollo con archivos abiertos.
npm --prefix bff install --no-audit --no-fund
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host '3/3 Subiendo a Netlify...' -ForegroundColor Cyan
if ($Preview) {
    npx --yes netlify-cli deploy
} else {
    npx --yes netlify-cli deploy --prod
}
exit $LASTEXITCODE
