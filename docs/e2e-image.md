# The E2E image

`ghcr.io/canikwe/mybudee-api` is the API loaded with the fixed E2E data, for
other repos' end-to-end tests. A caller starts it with one secret and needs no
Ruby, gems or Postgres of its own. It's built from the `e2e` stage of the
[Dockerfile](../Dockerfile).

This page is the contract the frontend relies on. A change to anything here
needs a matching change in the frontend's CI.

## Contract

| | |
|---|---|
| Image | `ghcr.io/canikwe/mybudee-api` (public, so pulling needs no login) |
| Tags | `staging`: the latest commit on `staging` that passed RSpec. `<commit SHA>`: that commit, for pinning. |
| Platform | `linux/amd64` |
| Port | `3001` (set `PORT` to change it) |
| API base URL | `http://localhost:3001/api/v1` |
| Browser origins | Any `http://localhost` or `http://127.0.0.1` port can call it |
| Ready check | `GET /status` answers `200` |
| Reset command | `docker exec <container> bin/e2e-seed` |
| Required env | `RAILS_MASTER_KEY`: decrypts `config/credentials.yml.enc`, where the API reads its JWT secret |

The E2E user is `e2e-robin` / `e2e-password-123`, with the data in
[`spec/e2e/seed.rb`](../spec/e2e/seed.rb). Its dates are in 2090. The reset
command puts that user and their data back to the seed's state, and leaves any
other data alone. It takes about 2 seconds.

## Using it in a GitHub Actions job

```yaml
steps:
  - name: Start the API
    env:
      RAILS_MASTER_KEY: ${{ secrets.RAILS_MASTER_KEY }}
    run: |
      docker run -d --name api -p 3001:3001 -e RAILS_MASTER_KEY ghcr.io/canikwe/mybudee-api:staging
      for i in $(seq 1 60); do
        curl -sf http://localhost:3001/status && exit 0
        sleep 1
      done
      docker logs api
      exit 1
```

Then point the app at `http://localhost:3001/api/v1`, and run
`docker exec api bin/e2e-seed` before each test.

The job needs no Postgres service and no `ruby/setup-ruby`, and it can run on
`ubuntu-latest`.

## What happens when it starts

1. It checks that `RAILS_MASTER_KEY` is set and decrypts the credentials.
2. It starts the bundled Postgres, which is reachable only inside the
   container.
3. It loads `db/schema.rb` and `spec/e2e/seed.rb`.
4. It starts the API on `$PORT`.

The API is ready within about 10 seconds of `docker run`. The data lives only
as long as the container.

If the image can't start, it exits with status 1 and an error naming what's
missing:

- `RAILS_MASTER_KEY is not set.`
- `RAILS_MASTER_KEY does not decrypt config/credentials.yml.enc.`
- `the bundled Postgres did not start`, followed by Postgres's log.
- `could not load db/schema.rb into the database at DATABASE_URL.`

## Debugging a run

- `docker logs api`: startup output and Puma's log.
- `docker exec api tail -n 200 log/test.log`: the API's request log. The API
  runs with `RAILS_ENV=test`, so its log goes to this file, not to stdout.
- `docker exec api bin/rails runner '...'`: run Ruby against the API's
  database.

## How it's built and published

The `e2e-image` job in [`.github/workflows/ci.yml`](../.github/workflows/ci.yml)
runs after RSpec passes:

- **Every run** (pull requests too): it builds the image, checks it refuses to
  start without `RAILS_MASTER_KEY`, starts it, waits for `/status` and runs
  the reset command. A pull request that breaks the image fails this job.
- **A push to `staging`** also pushes the image, tagged `staging` and with the
  commit SHA. Pull requests and failed runs push nothing.

Ruby comes from `.ruby-version`, passed as the `RUBY_VERSION` build arg, and
the gems come from `Gemfile.lock`. Postgres comes from `.postgres-version`,
passed as the `POSTGRES_MAJOR` build arg. Changing any of them needs no
Dockerfile edit.

`.postgres-version` holds the Postgres major version production runs
(`heroku pg:info -a my-budee-backend`). CI's RSpec job reads the same file, so
the specs and the image always run the same major version. When production's
Postgres moves to a new major version, change that one line.

To build and run it locally:

```sh
docker build --platform linux/amd64 --target e2e \
  --build-arg RUBY_VERSION="$(cat .ruby-version)" \
  --build-arg POSTGRES_MAJOR="$(cat .postgres-version)" -t mybudee-api:e2e .
RAILS_MASTER_KEY="$(cat config/master.key)" \
  docker run --rm -p 3001:3001 -e RAILS_MASTER_KEY mybudee-api:e2e
```

## Planned changes

- Once #57 moves the JWT secret to `ENV["JWT_SECRET"]`, the image will need
  `JWT_SECRET` instead of `RAILS_MASTER_KEY`. Any random value will work,
  because each container signs and checks its own tokens. `bin/e2e-start`'s
  secret check changes with it.
