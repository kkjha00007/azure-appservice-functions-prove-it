#!/usr/bin/env bash
set -euo pipefail
dotnet restore azure-appservice-functions-prove-it.sln
dotnet build azure-appservice-functions-prove-it.sln -c Release --no-restore
dotnet test azure-appservice-functions-prove-it.sln -c Release --no-build
dotnet publish src/Contoso.Platform.Api/Contoso.Platform.Api.csproj -c Release -o artifacts/api
dotnet publish src/Contoso.Platform.Functions/Contoso.Platform.Functions.csproj -c Release -o artifacts/functions
