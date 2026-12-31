# hermes-webui

![Version: 1.0.0](https://img.shields.io/badge/Version-1.0.0-informational?style=flat-square) ![Type: application](https://img.shields.io/badge/Type-application-informational?style=flat-square) ![AppVersion: 0.52.797](https://img.shields.io/badge/AppVersion-0.52.797-informational?style=flat-square)

Hermes WebUI, the self-hosted browser interface for the Hermes Agent.

**Homepage:** <https://github.com/nesquena/hermes-webui>

[Hermes WebUI](https://github.com/nesquena/hermes-webui) is a browser interface for the
[Hermes Agent](https://github.com/NousResearch/hermes-agent): chats, sessions, a file
browser and a terminal for the workspace, scheduled tasks and settings.

**Whoever can open the WebUI can run commands and read and write files in its pod.** Treat
its login like SSH access. The chart refuses to render an Ingress, an HTTPRoute or a
`NodePort`/`LoadBalancer` Service while no login is configured — see [Login](#login).

What to know before installing:

- **The chart does not deploy the Hermes Agent.** The WebUI starts without one, but cannot
  answer chats. [Connecting an agent](#connecting-an-agent) shows both ways to add it.
- **There is always exactly one pod**, and an update stops it before starting the next. The
  WebUI keeps its state in files and its running chats in memory.
- **Every start needs PyPI.** The image installs its Python dependencies when it starts. That
  takes about ten seconds, and without access to `pypi.org` and `files.pythonhosted.org`
  the pod does not come up.
- **The chart follows the upstream's stable releases only.** The image registry does not
  tell them from the experimental ones; the chart checks the upstream's git tags.

The pod runs as a non-root user with a read-only root filesystem and without any
capabilities. The image itself is made to start as root; the chart uses the upstream's
non-root path and prepares `/app` in an init container for it.

## Installation

From the Helm repository:

```bash
helm repo add rgielen https://rgielen.github.io/charts
helm repo update
helm install my-hermes-webui rgielen/hermes-webui --version 1.0.0
```

Or directly from the OCI registry:

```bash
helm install my-hermes-webui oci://ghcr.io/rgielen/charts/hermes-webui --version 1.0.0
```

## Source Code

* <https://github.com/nesquena/hermes-webui>
* <https://github.com/rgielen/charts>

## Values

### Workload

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| affinity | object | `{}` | Affinity rules for the pod. |
| containerSecurityContext | object | `{"allowPrivilegeEscalation":false,"capabilities":{"drop":["ALL"]},"readOnlyRootFilesystem":true}` | Container security context, also used for the init container that copies the application. |
| fullnameOverride | string | `""` | Overrides the full name of the generated resources. |
| livenessProbe | object | `{"failureThreshold":3,"httpGet":{"path":"/health","port":"http"},"periodSeconds":30,"timeoutSeconds":8}` | Liveness probe. |
| nameOverride | string | `""` | Overrides the chart name used in resource names. |
| nodeSelector | object | `{}` | Node selector for the pod. |
| podAnnotations | object | `{}` | Annotations added to the pod. |
| podLabels | object | `{}` | Labels added to the pod. |
| podSecurityContext | object | `{"fsGroup":1024,"fsGroupChangePolicy":"OnRootMismatch","runAsGroup":1024,"runAsNonRoot":true,"runAsUser":1024,"seccompProfile":{"type":"RuntimeDefault"}}` | Pod security context. `runAsUser` and `runAsGroup` are also passed on as `WANTED_UID` and `WANTED_GID`, because the image's entrypoint exits when they differ from the user it runs as. 1024 is the user the image is built with. For an existing volume, use the IDs that own its files. |
| priorityClassName | string | `""` | Priority class of the pod. |
| readinessProbe | object | `{"failureThreshold":3,"httpGet":{"path":"/health","port":"http"},"periodSeconds":10,"timeoutSeconds":3}` | Readiness probe. `/health` needs no login. |
| resources | object | `{"limits":{"memory":"1Gi"},"requests":{"cpu":"100m","memory":"256Mi"}}` | Resource requests and limits, also used for the init container that copies the application. Sized for the WebUI alone. An agent running inside the pod needs considerably more memory. |
| scratch | object | `{"app":{"sizeLimit":"1Gi"},"tmp":{"sizeLimit":"512Mi"},"uvCache":{"sizeLimit":"1Gi"}}` | Temporary volumes the read-only root filesystem makes necessary. They start empty with every pod. Going over a limit evicts the pod. |
| scratch.app.sizeLimit | string | `"1Gi"` | Limit for `/app`: the application and its virtual environment, about 100 MiB. An agent installed into it takes several times that. |
| scratch.tmp.sizeLimit | string | `"512Mi"` | Limit for `/tmp`. |
| scratch.uvCache.sizeLimit | string | `"1Gi"` | Limit for `/uv_cache`, the download cache of the package installer, about 75 MiB. |
| serviceAccount | object | `{"annotations":{},"automountServiceAccountToken":false,"create":true,"name":""}` | Service account used by the pod. |
| serviceAccount.annotations | object | `{}` | Annotations added to the service account. |
| serviceAccount.automountServiceAccountToken | bool | `false` | Mount an API token into the pod. The WebUI does not call the Kubernetes API, and whoever can use the WebUI could read the token. |
| serviceAccount.create | bool | `true` | Create a service account for the pod. |
| serviceAccount.name | string | `""` | Name of the service account; empty derives it from the release name. |
| startupProbe | object | `{"failureThreshold":60,"httpGet":{"path":"/health","port":"http"},"periodSeconds":5,"timeoutSeconds":3}` | Startup probe. The pod installs its Python dependencies before it listens, which takes about ten seconds on a fast connection; this allows five minutes. |
| tolerations | list | `[]` | Tolerations for the pod. |

### Extensions

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| extraEnv | list | `[]` | Additional environment variables, in the shape of a container's `env`. They override everything else. |
| extraEnvFrom | list | `[]` | Additional environment sources, in the shape of a container's `envFrom`. |
| extraInitContainers | list | `[]` | Additional init containers. They run after the one that copies the application. |
| extraObjects | list | `[]` | Additional manifests to deploy with the release. Strings are templated. |
| extraVolumeMounts | list | `[]` | Additional volume mounts for the WebUI container. |
| extraVolumes | list | `[]` | Additional volumes. |

### Networking

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| httpRoute | object | `{"annotations":{},"enabled":false,"hostnames":[],"matches":[{"path":{"type":"PathPrefix","value":"/"}}],"parentRefs":[]}` | Gateway API HTTPRoute for the WebUI, as an alternative to the Ingress. Needs a login to be configured, and the Gateway API CRDs in the cluster. |
| httpRoute.annotations | object | `{}` | Annotations added to the HTTPRoute. |
| httpRoute.enabled | bool | `false` | Create an HTTPRoute. |
| httpRoute.hostnames | list | `[]` | Hostnames the route answers on. |
| httpRoute.matches | list | `[{"path":{"type":"PathPrefix","value":"/"}}]` | Request matches. |
| httpRoute.parentRefs | list | `[]` | Gateways the route attaches to, e.g. `[{name: public, namespace: gateway}]`. |
| ingress | object | `{"annotations":{},"className":"","enabled":false,"hosts":[],"tls":[]}` | Ingress for the WebUI. Needs a login to be configured. |
| ingress.annotations | object | `{}` | Annotations added to the Ingress. |
| ingress.className | string | `""` | Ingress class name. |
| ingress.enabled | bool | `false` | Create an Ingress. |
| ingress.hosts | list | `[]` | Hosts and paths. Each entry is `{host: hermes.example.com, paths: [{path: /, pathType: Prefix}]}`. |
| ingress.tls | list | `[]` | TLS configuration, in the shape of the Ingress `spec.tls`. |
| service | object | `{"annotations":{},"port":8787,"type":"ClusterIP"}` | Service in front of the WebUI. |
| service.annotations | object | `{}` | Annotations added to the Service. |
| service.port | int | `8787` | Service port. |
| service.type | string | `"ClusterIP"` | Service type. Anything but `ClusterIP` needs a login to be configured. |

### Image

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| image | object | `{"pullPolicy":"IfNotPresent","repository":"ghcr.io/nesquena/hermes-webui","tag":""}` | Image to deploy. The upstream publishes linux/amd64 and linux/arm64. |
| image.pullPolicy | string | `"IfNotPresent"` | Image pull policy. |
| image.repository | string | `"ghcr.io/nesquena/hermes-webui"` | Image repository. |
| image.tag | string | the chart's `appVersion` | Image tag. The bare version tags mix the upstream's stable and experimental releases; the chart's `appVersion` is always a stable one. |
| imagePullSecrets | list | `[]` | Secrets used to pull the image from a private registry. |

### Persistence

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| persistence | object | `{"home":{"accessModes":["ReadWriteOnce"],"annotations":{},"enabled":true,"existingClaim":"","size":"5Gi","storageClass":""},"workspace":{"accessModes":["ReadWriteOnce"],"annotations":{},"enabled":true,"existingClaim":"","size":"10Gi","storageClass":""}}` | Persistent volumes. Both are on by default. |
| persistence.home | object | `{"accessModes":["ReadWriteOnce"],"annotations":{},"enabled":true,"existingClaim":"","size":"5Gi","storageClass":""}` | Volume for `webui.hermesHome`: settings, sessions, attachments, and the configuration and credentials of the agent. |
| persistence.home.accessModes | list | `["ReadWriteOnce"]` | Access modes of the claim. |
| persistence.home.annotations | object | `{}` | Annotations added to the claim, e.g. `helm.sh/resource-policy: keep` to keep it when the release is uninstalled. |
| persistence.home.enabled | bool | `true` | Keep it on a PersistentVolumeClaim. Without one, everything in it is gone with every restart of the pod. |
| persistence.home.existingClaim | string | `""` | Name of an existing claim to use instead of creating one. |
| persistence.home.size | string | `"5Gi"` | Size of the claim. |
| persistence.home.storageClass | string | `""` | Storage class; empty uses the cluster's default. |
| persistence.workspace | object | `{"accessModes":["ReadWriteOnce"],"annotations":{},"enabled":true,"existingClaim":"","size":"10Gi","storageClass":""}` | Volume for `webui.workspace`: the files the user and the agent work on. |
| persistence.workspace.accessModes | list | `["ReadWriteOnce"]` | Access modes of the claim. |
| persistence.workspace.annotations | object | `{}` | Annotations added to the claim, e.g. `helm.sh/resource-policy: keep` to keep it when the release is uninstalled. |
| persistence.workspace.enabled | bool | `true` | Keep it on a PersistentVolumeClaim of its own. Without one, the files in it are gone with every restart of the pod. |
| persistence.workspace.existingClaim | string | `""` | Name of an existing claim to use instead of creating one. |
| persistence.workspace.size | string | `"10Gi"` | Size of the claim. |
| persistence.workspace.storageClass | string | `""` | Storage class; empty uses the cluster's default. |

### Authentication

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| webui.auth.cookieName | string | `""` | Name of the session cookie; empty uses the upstream default. Set it when several instances share a hostname. (`HERMES_WEBUI_COOKIE_NAME`) |
| webui.auth.existingSecret | string | `""` | Name of an existing Secret with the sensitive settings, one key per environment variable: `HERMES_WEBUI_PASSWORD`, `HERMES_WEBUI_OIDC_CLIENT_SECRET`, `HERMES_WEBUI_GATEWAY_API_KEY`. It takes precedence over the values below. The chart cannot look inside, so make sure it holds the password if that is meant to be the login. |
| webui.auth.oidc | object | `{"allowClaim":"","allowValues":[],"clientId":"","clientSecret":"","issuer":"","redirectUri":"","scopes":[]}` | Login through an OpenID Connect provider. The upstream switches it on only when `issuer`, `clientId`, `allowClaim` and `allowValues` are all set. |
| webui.auth.oidc.allowClaim | string | `""` | Claim that decides who may log in, e.g. `email` or `groups`. (`HERMES_WEBUI_OIDC_ALLOW_CLAIM`) |
| webui.auth.oidc.allowValues | list | `[]` | Values of that claim that may log in. (`HERMES_WEBUI_OIDC_ALLOW_VALUES`) |
| webui.auth.oidc.clientId | string | `""` | Client ID. (`HERMES_WEBUI_OIDC_CLIENT_ID`) |
| webui.auth.oidc.clientSecret | string | `""` | Client secret; empty for a public client. (`HERMES_WEBUI_OIDC_CLIENT_SECRET`) |
| webui.auth.oidc.issuer | string | `""` | Issuer URL. (`HERMES_WEBUI_OIDC_ISSUER`) |
| webui.auth.oidc.redirectUri | string | `""` | Redirect URI registered with the provider; empty derives it from the request as `<scheme>://<host>/api/auth/oidc/callback`. (`HERMES_WEBUI_OIDC_REDIRECT_URI`) |
| webui.auth.oidc.scopes | list | `[]` | Requested scopes; empty uses the upstream default. (`HERMES_WEBUI_OIDC_SCOPES`) |
| webui.auth.password | string | `""` | Login password. (`HERMES_WEBUI_PASSWORD`) |
| webui.auth.secureCookie | string | `""` | Whether the session cookie carries the Secure flag. Set it to `true` when TLS ends at a proxy in front of the WebUI. Empty lets the WebUI decide by what it sees, which is plain http in that case. Also decides whether OIDC redirect URIs start with https. (`HERMES_WEBUI_SECURE`) |
| webui.auth.sessionTtlSeconds | string | `""` | How long a login stays valid, in seconds; empty uses the upstream default of 30 days. (`HERMES_WEBUI_SESSION_TTL`) |

### Hermes gateway

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| webui.gateway.apiKey | string | `""` | API key of the gateway, its `API_SERVER_KEY`. (`HERMES_WEBUI_GATEWAY_API_KEY`) |
| webui.gateway.chat | bool | `false` | Send chats to the gateway. Otherwise the WebUI only reads its status and expects the agent inside its own pod. (`HERMES_WEBUI_CHAT_BACKEND=gateway`) |
| webui.gateway.url | string | `""` | URL of a Hermes gateway running elsewhere, e.g. `http://hermes-agent:8642`. (`HERMES_WEBUI_GATEWAY_BASE_URL`) |
| webui.gateway.useRunsApi | bool | `false` | Use the gateway's runs API for chats. Needed for the prompts that ask for approval before a guarded tool runs. (`HERMES_WEBUI_GATEWAY_USE_RUNS_API`) |

### WebUI

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| webui.hermesHome | string | `"/data"` | Directory for settings, sessions and the agent's configuration; the mount point of the `home` volume. The WebUI's own state goes into its `webui` subdirectory. (`HERMES_HOME`, `HERMES_WEBUI_STATE_DIR`) |
| webui.port | int | `8787` | Port the WebUI listens on. (`HERMES_WEBUI_PORT`) |
| webui.shutdownDrainSeconds | int | `90` | How long a stopping WebUI waits for running chats to finish. The grace period of the pod is this plus 30 seconds. (`HERMES_WEBUI_SHUTDOWN_DRAIN_SECONDS`) |
| webui.workspace | string | `"/workspace"` | Directory the WebUI opens by default; the mount point of the `workspace` volume. (`HERMES_WEBUI_DEFAULT_WORKSPACE`) |

### Reverse proxy

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| webui.proxy.allowedOrigins | list | `[]` | Further origins allowed to send requests, with scheme, e.g. `https://hermes.example.com`. Only needed when the proxy changes the Host header. (`HERMES_WEBUI_ALLOWED_ORIGINS`) |
| webui.proxy.loginRateLimitPerClient | bool | `false` | Count failed logins per client instead of for all users behind the proxy together. Only safe with a proxy that appends to `X-Forwarded-For` or overwrites it. Needs `trustForwardedFor` and `trustedProxyCidrs`. (`HERMES_WEBUI_LOGIN_RATE_LIMIT_PER_CLIENT`) |
| webui.proxy.sseChunked | bool | `false` | Send event streams as HTTP chunks, for proxies that otherwise hold them back until they end. (`HERMES_WEBUI_SSE_CHUNKED`) |
| webui.proxy.trustForwardedFor | bool | `false` | Take the client address from `X-Forwarded-For`, for requests that come from `trustedProxyCidrs`. (`HERMES_WEBUI_TRUST_FORWARDED_FOR`) |
| webui.proxy.trustForwardedHost | bool | `false` | Accept `X-Forwarded-Host` in the origin check. Only needed behind a proxy that rewrites the Host header. (`HERMES_WEBUI_TRUST_FORWARDED_HOST`) |
| webui.proxy.trustForwardedProto | bool | `false` | Recognise https by `X-Forwarded-Proto`. (`HERMES_WEBUI_TRUST_FORWARDED_PROTO`) |
| webui.proxy.trustedProxyCidrs | list | `[]` | Addresses or CIDRs of the proxy, as the pod sees them. Keep the list as narrow as the cluster allows. (`HERMES_WEBUI_TRUSTED_PROXY_CIDRS`) |

## Login

Set one of these before you expose the WebUI:

| Login | Values |
| --- | --- |
| Password | `webui.auth.password`, or a `HERMES_WEBUI_PASSWORD` key in `webui.auth.existingSecret` |
| OpenID Connect | `webui.auth.oidc.issuer`, `clientId`, `allowClaim` and `allowValues` |
| A login proxy that sends the user name in a header | `HERMES_WEBUI_TRUSTED_AUTH_HEADER` in `extraEnv`, and the proxy's address in `webui.proxy.trustedProxyCidrs` |

For GitOps, keep the sensitive settings in a Secret of your own:

```yaml
apiVersion: v1
kind: Secret
metadata:
  name: hermes-webui-secrets
stringData:
  HERMES_WEBUI_PASSWORD: "..."
```

```yaml
webui:
  auth:
    existingSecret: hermes-webui-secrets
```

The chart cannot see what an existing Secret contains. If the password key is missing from
it, the WebUI starts without a login.

A changed existing Secret does not restart the pod. Restart it yourself with
`kubectl rollout restart deployment/<name>`.

Without a login, the chart installs only as long as the Service stays a `ClusterIP`. Every
pod in the cluster can then still use the WebUI, unless a NetworkPolicy prevents it.

## Behind an Ingress

```yaml
ingress:
  enabled: true
  className: nginx
  hosts:
    - host: hermes.example.com
      paths:
        - path: /
  tls:
    - secretName: hermes-tls
      hosts:
        - hermes.example.com

webui:
  auth:
    existingSecret: hermes-webui-secrets
    secureCookie: true
```

Set `secureCookie: true` whenever TLS ends in front of the WebUI. The WebUI only sees plain
http then, and would send its session cookie without the Secure flag and build OIDC redirect
URIs with `http://`.

Answers arrive as event streams. The WebUI asks nginx-style proxies not to buffer them and
sends a sign of life every five seconds, so the usual controllers need no annotations. For
proxies that hold the stream back anyway, there is `webui.proxy.sseChunked`.

Failed logins are counted per client address, and behind a proxy all users share one. To
count them separately, tell the WebUI which proxy to believe:

```yaml
webui:
  proxy:
    trustForwardedFor: true
    trustedProxyCidrs:
      - 10.42.0.15/32        # the ingress controller, as the pod sees it
    loginRateLimitPerClient: true
```

This is only safe with a proxy that appends to `X-Forwarded-For` or overwrites it.
Everything inside `trustedProxyCidrs` can claim to be any client, so do not list the whole
pod network.

## Storage

Two volumes, each on a claim of its own by default:

| Volume | Mounted at | Holds | Turn off with |
| --- | --- | --- | --- |
| `home` | `webui.hermesHome` (`/data`) | settings, sessions, attachments, the agent's configuration and credentials | `persistence.home.enabled=false` |
| `workspace` | `webui.workspace` (`/workspace`) | the files you and the agent work on | `persistence.workspace.enabled=false` |

Without a claim, the content is gone with every restart of the pod. Uninstalling the release
deletes both claims; set the annotation `helm.sh/resource-policy: keep` on a claim to keep it.

For an existing volume, set `podSecurityContext.runAsUser`, `runAsGroup` and `fsGroup` to
the IDs that own its files. The chart passes the user on to the image, which refuses to start
when the two differ.

## Connecting an agent

### An agent in its own pod

This keeps the agent's image, updates and resources separate from the WebUI. Run
[`nousresearch/hermes-agent`](https://hub.docker.com/r/nousresearch/hermes-agent) with
`gateway run`, `API_SERVER_ENABLED=true`, `API_SERVER_HOST=0.0.0.0` and an `API_SERVER_KEY`
of at least 16 characters, and point the WebUI at it:

```yaml
webui:
  auth:
    existingSecret: hermes-webui-secrets   # also holds HERMES_WEBUI_GATEWAY_API_KEY
  gateway:
    url: http://hermes-agent:8642
    chat: true
    useRunsApi: true
```

`HERMES_WEBUI_GATEWAY_API_KEY` is the agent's `API_SERVER_KEY`. The model provider is
configured on the agent.

The agent works on its own file system. For the WebUI's file browser to show the files the
agent works on, both pods have to mount the same claim at the same path.

### An agent inside the WebUI's pod

The WebUI can also run the agent in its own process. It then needs the agent's source at
`/opt/hermes`, which an init container copies from the agent's image:

```yaml
resources:
  requests:
    cpu: 100m
    memory: 1Gi
  limits:
    memory: 3Gi

scratch:
  app:
    sizeLimit: 4Gi
  uvCache:
    sizeLimit: 4Gi

extraEnv:
  - name: HERMES_WEBUI_AGENT_DIR
    value: /opt/hermes

extraInitContainers:
  - name: agent-source
    image: nousresearch/hermes-agent:v2026.9.24
    workingDir: /opt/hermes
    # Leaves out what the WebUI installs itself, and files only root may read.
    command:
      - sh
      - -ec
      - >-
        cp -R --no-preserve=ownership,timestamps
        $(ls -A | grep -vxE '.playwright|.venv|node_modules') /agent/
    securityContext:
      readOnlyRootFilesystem: true
      allowPrivilegeEscalation: false
      capabilities:
        drop:
          - ALL
    volumeMounts:
      - name: agent
        mountPath: /agent

extraVolumes:
  - name: agent
    emptyDir:
      sizeLimit: 1Gi

extraVolumeMounts:
  - name: agent
    mountPath: /opt/hermes
    readOnly: true
```

Every start then also installs the agent's dependencies from PyPI, which takes longer and
can bring in newer versions than the last start did. The upstream makes no promise about
which agent versions a WebUI version works with, so try a new combination before you rely on
it.

## Updates and restarts

An update or a changed value replaces the pod, and the WebUI is unavailable until the new one
has installed its dependencies. A stopping WebUI waits up to `webui.shutdownDrainSeconds` for
running chats to finish. The image does not pass the stop signal on to the WebUI, so the chart
does that in a `preStop` hook.

A pod that keeps restarting with `Installing hermes-webui dependencies` as the last step in
its log cannot reach PyPI.

## Environment variable mapping

| Variable | Value |
| --- | --- |
| `HERMES_WEBUI_HOST` | always `0.0.0.0` |
| `HERMES_WEBUI_PORT` | `webui.port` |
| `HERMES_HOME` | `webui.hermesHome` |
| `HERMES_WEBUI_STATE_DIR` | always `<webui.hermesHome>/webui` |
| `HERMES_WEBUI_DEFAULT_WORKSPACE` | `webui.workspace` |
| `HERMES_WEBUI_SHUTDOWN_DRAIN_SECONDS` | `webui.shutdownDrainSeconds` |
| `WANTED_UID`, `WANTED_GID` | `podSecurityContext.runAsUser`, `podSecurityContext.runAsGroup` |
| `HERMES_WEBUI_PASSWORD` | `webui.auth.password` |
| `HERMES_WEBUI_SESSION_TTL` | `webui.auth.sessionTtlSeconds` |
| `HERMES_WEBUI_COOKIE_NAME` | `webui.auth.cookieName` |
| `HERMES_WEBUI_SECURE` | `webui.auth.secureCookie` |
| `HERMES_WEBUI_OIDC_ISSUER` | `webui.auth.oidc.issuer` |
| `HERMES_WEBUI_OIDC_CLIENT_ID` | `webui.auth.oidc.clientId` |
| `HERMES_WEBUI_OIDC_CLIENT_SECRET` | `webui.auth.oidc.clientSecret` |
| `HERMES_WEBUI_OIDC_ALLOW_CLAIM` | `webui.auth.oidc.allowClaim` |
| `HERMES_WEBUI_OIDC_ALLOW_VALUES` | `webui.auth.oidc.allowValues` |
| `HERMES_WEBUI_OIDC_REDIRECT_URI` | `webui.auth.oidc.redirectUri` |
| `HERMES_WEBUI_OIDC_SCOPES` | `webui.auth.oidc.scopes` |
| `HERMES_WEBUI_TRUST_FORWARDED_FOR` | `webui.proxy.trustForwardedFor` |
| `HERMES_WEBUI_TRUST_FORWARDED_PROTO` | `webui.proxy.trustForwardedProto` |
| `HERMES_WEBUI_TRUST_FORWARDED_HOST` | `webui.proxy.trustForwardedHost` |
| `HERMES_WEBUI_TRUSTED_PROXY_CIDRS` | `webui.proxy.trustedProxyCidrs` |
| `HERMES_WEBUI_LOGIN_RATE_LIMIT_PER_CLIENT` | `webui.proxy.loginRateLimitPerClient` |
| `HERMES_WEBUI_ALLOWED_ORIGINS` | `webui.proxy.allowedOrigins` |
| `HERMES_WEBUI_SSE_CHUNKED` | `webui.proxy.sseChunked` |
| `HERMES_WEBUI_GATEWAY_BASE_URL` | `webui.gateway.url` |
| `HERMES_WEBUI_GATEWAY_API_KEY` | `webui.gateway.apiKey` |
| `HERMES_WEBUI_CHAT_BACKEND` | `gateway` when `webui.gateway.chat` is set |
| `HERMES_WEBUI_GATEWAY_USE_RUNS_API` | `webui.gateway.useRunsApi` |

The WebUI reads about a hundred more variables. Set them through `extraEnv`; the upstream
describes the common ones in its
[`.env.example`](https://github.com/nesquena/hermes-webui/blob/master/.env.example). Those
most likely to matter in a cluster:

| Variable | Purpose |
| --- | --- |
| `HERMES_WEBUI_SKIP_ONBOARDING` | `1` skips the first-run wizard, for an instance configured from outside |
| `HERMES_WEBUI_DEFAULT_MODEL` | model preselected for new chats |
| `HERMES_WEBUI_PASSKEY` | `1` offers passkeys as a login |
| `HERMES_WEBUI_TRUSTED_AUTH_HEADER` | header in which a login proxy sends the user name |
| `HERMES_WEBUI_TRUSTED_AUTH_LOGOUT_URL` | where that proxy logs a user out |
| `HERMES_WEBUI_MAX_UPLOAD_MB` | size limit for uploads |
| `HERMES_WEBUI_CSP_IMG_EXTRA` | further origins images may be loaded from |
| `HERMES_WEBUI_AGENT_DIR` | the agent's source, when the agent runs inside the pod |

TLS stays with the Ingress or Gateway: `HERMES_WEBUI_TLS_CERT` and `HERMES_WEBUI_TLS_KEY`
make the WebUI serve https itself, but the chart's probes and Ingress speak plain http.

## Maintainers

| Name | Email | URL |
| ---- | ------ | --- |
| rgielen |  | <https://github.com/rgielen> |

----
_This file is generated by [helm-docs](https://github.com/norwoodj/helm-docs). Edit `values.yaml` comments, the chart's `README.md.gotmpl`, or the shared `.helm-docs.gotmpl` — not this file._
