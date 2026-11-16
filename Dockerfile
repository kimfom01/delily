# syntax=docker/dockerfile:1

# The Alpine ASP.NET runtime image is currently smaller than
# 10.0-noble-chiseled (~53 MB vs ~54 MB compressed), so Alpine is the runtime.
# The SDK image is also Alpine so restore/publish runs against musl.
FROM mcr.microsoft.com/dotnet/sdk:10.0-alpine AS build
WORKDIR /src

# Copy project files first so the restore layer is reused whenever only source
# code changes. The Host project references every other source project.
COPY Directory.Build.props .editorconfig ./
COPY src/Delily.Host/Delily.Host.csproj src/Delily.Host/
COPY src/Delily.Abuse/Delily.Abuse.csproj src/Delily.Abuse/
COPY src/Delily.Api/Delily.Api.csproj src/Delily.Api/
COPY src/Delily.Auth/Delily.Auth.csproj src/Delily.Auth/
COPY src/Delily.Delivery/Delily.Delivery.csproj src/Delily.Delivery/
COPY src/Delily.Mime/Delily.Mime.csproj src/Delily.Mime/
COPY src/Delily.Observability/Delily.Observability.csproj src/Delily.Observability/
COPY src/Delily.Protocols.Imap/Delily.Protocols.Imap.csproj src/Delily.Protocols.Imap/
COPY src/Delily.Protocols.Jmap/Delily.Protocols.Jmap.csproj src/Delily.Protocols.Jmap/
COPY src/Delily.Protocols.Smtp/Delily.Protocols.Smtp.csproj src/Delily.Protocols.Smtp/
COPY src/Delily.Queue/Delily.Queue.csproj src/Delily.Queue/
COPY src/Delily.Storage/Delily.Storage.csproj src/Delily.Storage/
COPY src/Delily.Transport/Delily.Transport.csproj src/Delily.Transport/

RUN dotnet restore src/Delily.Host/Delily.Host.csproj

COPY src/ src/

RUN dotnet publish src/Delily.Host/Delily.Host.csproj \
        --configuration Release \
        --no-restore \
        --output /app/publish \
        /p:UseAppHost=false

FROM mcr.microsoft.com/dotnet/aspnet:10.0-alpine AS runtime
WORKDIR /app

# HTTP uses the ASP.NET Core container default. SMTP/IMAP listeners are added in
# Phase 1. Ports 25 and 143 are privileged: grant NET_BIND_SERVICE or set
# net.ipv4.ip_unprivileged_port_start=0 when running the container non-root.
ENV ASPNETCORE_HTTP_PORTS=8080
EXPOSE 8080 25 587 465 143 993

# Delily:Storage:BlobPath defaults to "data/blobs" relative to this directory.
# Keep only the writable data directory owned by the non-root app user.
RUN mkdir -p /app/data/blobs && chown -R "$APP_UID:$APP_UID" /app/data

COPY --from=build /app/publish ./

USER $APP_UID

HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 \
    CMD wget -q -O /dev/null "http://127.0.0.1:${ASPNETCORE_HTTP_PORTS:-8080}/health/live" || exit 1

ENTRYPOINT ["dotnet", "Delily.Host.dll"]
