Test-only RSA key and its JWKS, used by `auth.rs` unit tests to sign fake
Cognito ID tokens. Generated with `openssl genrsa 2048`. Not a secret: it
signs nothing outside tests.

`apple_test_key.pem` and `apple_test_key.pub.pem`: a test-only P-256 key,
used by `apple.rs` unit tests to sign and check a fake Sign in with Apple
client secret. Generated with `openssl ecparam -name prime256v1 -genkey`.
Not a secret: it isn't registered with Apple.
