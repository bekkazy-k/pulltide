# Security

Please do not report a vulnerability in a public issue. Use **Security → Report a vulnerability** on the repository page.

Pulltide works with a GitHub token, so these areas matter most:

- the token must go only to `api.github.com`
- the token must never appear in files, logs or error messages
- the client must send only read requests
