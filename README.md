# Sauron OIDC - Mojolicious REST API with OIDC Authentication

A minimal Mojolicious REST API for testing OpenID Connect (OIDC) authentication flows.

## Quick Start

1. Copy `.env.example` to `.env` and fill in your OIDC provider credentials:
   ```bash
   cp .env.example .env
   # Edit .env with your client_id, client_secret, issuer, etc.
   ```

2. Build and run with Docker:
   ```bash
   docker compose up --build
   ```

3. Or run locally (requires Perl + cpanm):
   ```bash
   cpanm --installdeps .
   ./script/sauron-oidc daemon
   ```

## OIDC Provider Setup

Register your app with an OIDC provider (Google, Keycloak, Auth0, etc.) and set:

- **Redirect URI**: `http://localhost:3000/auth/callback`
- **Scopes**: `openid email profile`

### Example: Google

1. Go to [Google Cloud Console](https://console.cloud.google.com/apis/credentials)
2. Create OAuth 2.0 credentials
3. Set redirect URI to `http://localhost:3000/auth/callback`
4. Set the `OIDC_CLIENT_ID` and `OIDC_CLIENT_SECRET`

### Example: Keycloak

Update `sauron-oidc.conf` to point to your Keycloak realm:
```perl
oidc => {
    issuer       => 'http://localhost:8080/realms/myrealm',
    authorize_url => 'http://localhost:8080/realms/myrealm/protocol/openid-connect/auth',
    token_url     => 'http://localhost:8080/realms/myrealm/protocol/openid-connect/token',
    ...
}
```

## API Endpoints

| Endpoint | Auth | Description |
|----------|------|-------------|
| `GET /api/health` | No | Service health check |
| `GET /auth/login` | No | Initiates OIDC login flow |
| `GET /auth/callback` | No | Handles OIDC provider callback |
| `GET /auth/logout` | No | Ends session and redirects to provider logout |
| `GET /api/profile` | Yes | Returns authenticated user profile + token info |
| `GET /api/verify` | Yes | Verifies access token with the provider |

## Authentication Flow

```
Browser → GET /auth/login
                ↓
        Redirect to OIDC Provider
                ↓
        User authenticates
                ↓
        Redirect to /auth/callback?code=...&state=...
                ↓
        Exchange code for tokens (access_token, id_token, refresh_token)
                ↓
        Validate id_token (issuer, audience, expiry, nonce)
                ↓
        Establish session → Redirect to /api/profile
```

## Security

- **CSRF protection**: State parameter validated on callback
- **Nonce validation**: Prevents id_token replay attacks
- **id_token validation**: Checks issuer, audience, and expiry
- **Session-based auth**: Protected routes require authenticated session

## Configuration

All config lives in `sauron-oidc.conf` and can be overridden via environment variables:
- `OIDC_CLIENT_ID`
- `OIDC_CLIENT_SECRET`
- `OIDC_ISSUER`
- `OIDC_REDIRECT_URI`