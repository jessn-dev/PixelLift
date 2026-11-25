Test-only RSA key and its JWKS, used by `auth.rs` unit tests to sign fake
Cognito ID tokens. Generated with `openssl genrsa 2048`. Not a secret: it
signs nothing outside tests.
