# myBudee | Backend

myBudee is a web application written with a Next.js frontend and a Rails API backend. It authorizes the user and sends back a token using JWT, authenticates users through BCrypt, and sends user-specific database information through serialization and custom methods.

## The original 2019 version

This demo video shows myBudee as it was first built in 2019, before the app was modernized.

[myBudee demo (2019)](https://youtu.be/q1ODMvxXRG0)

## Installation

The API serves the [myBudee frontend](https://github.com/canikwe/mybudee-frontend). Set up the backend first, then follow the frontend's README.

### Prerequisites

- **Ruby**: the version in [`.ruby-version`](.ruby-version). Version managers such as rbenv, chruby and asdf read that file. See [Installing Ruby](https://www.ruby-lang.org/en/documentation/installation/).
- **PostgreSQL**: installed and running locally. See [PostgreSQL downloads](https://www.postgresql.org/download/). The app connects through the local socket as a PostgreSQL role named after your system user, and `bin/setup` creates the databases, so that role must exist and be allowed to create databases. Some installs, such as Ubuntu's, create only a `postgres` role; add yours with `sudo -u postgres createuser --createdb "$USER"`. The database names are in [`config/database.yml`](config/database.yml).

Rails 8.1 is one of the app's gems, so you don't install it separately. The [Rails 8.1 guides](https://guides.rubyonrails.org/v8.1/) cover it.

### Setup

```bash
git clone https://github.com/canikwe/mybudee-backend.git
cd mybudee-backend
bin/setup
```

`bin/setup` installs Bundler and the gems, then runs `bin/rails db:prepare`, which creates the development and test databases, loads the schema and seeds the development database with the sample users in [`db/seeds.rb`](db/seeds.rb). It's safe to run again while both databases exist.

#### If you set up the app before the databases were renamed

The databases used to be called `myNetwork-backend_development` and `myNetwork-backend_test`. To keep your development data, stop the server and rename **both** before you run `bin/setup`:

```bash
psql -d postgres -c 'ALTER DATABASE "myNetwork-backend_development" RENAME TO mybudee_development'
psql -d postgres -c 'ALTER DATABASE "myNetwork-backend_test" RENAME TO mybudee_test'
```

If either database is missing, `bin/setup` creates it and then seeds development, which deletes the users, contacts and reminders already there.

If you don't need the old data, run `bin/setup` to start fresh, then remove the old databases with `dropdb`.

### The master key

The secret that signs login tokens is in `config/credentials.yml.enc`, which only `config/master.key` decrypts. Git ignores that key, so a clone doesn't have it. If you work on myBudee with the maintainer, ask them for it and save it as `config/master.key`.

Without a key, the server still starts and `/status` and `/api-docs` work, but logging in, signing up and any request that sends a token return a 500 error (`HMAC key expected to be a String`). A request without a token still gets the usual 401 "Please log in", so that response doesn't mean the key works. The test suite fails the same way.

If you don't have the key, you can still run the API with your own development credentials:

```bash
VISUAL="nano" bin/rails credentials:edit --environment development
```

Rails opens the file in `$VISUAL` or `$EDITOR`; with neither set it only prints a hint, so the command names one, and running it again with an editor picks up where it left off; use any editor you like, adding its wait flag if it opens a window (for example `VISUAL="code --wait"`). In the editor, add a line `JWT_secret: ` followed by a long random string (for example from `openssl rand -hex 64`), then save and close. Rails creates `config/credentials/development.yml.enc` and its key, `config/credentials/development.key`, and adds the key to `.gitignore`. Don't commit these files or the `.gitignore` change. The tests still need the master key. See [Custom credentials](https://guides.rubyonrails.org/v8.1/security.html#custom-credentials) for how credentials work.

### Running the server

```bash
bin/rails server
```

The API runs on [localhost:3000](http://localhost:3000). [localhost:3000/status](http://localhost:3000/status) shows `"database":"up"` when it can reach PostgreSQL.

## API docs

Swagger UI for the API is at `/api-docs` on each environment, such as [localhost:3000/api-docs](http://localhost:3000/api-docs). It lists every route with its parameters, request body and response shapes, and sends requests to the environment that served it. For a protected route, log in with `POST /api/v1/login`, then paste the `token` from its response into **Authorize**. Production's docs are read-only: they have no **Try it out**, so use staging or your local server to send requests.

The docs come from [`docs/api/openapi.yaml`](docs/api/openapi.yaml), which the request specs generate. After changing a route, or what it accepts or returns, regenerate the file and commit it:

```bash
bin/generate-api-docs
```

CI fails when the committed file doesn't match the specs.

The same file can generate a typed API client. Each route has an operation ID for its method name, and users, contacts, reminders and encounters each have one named schema. Each environment serves the file at `/api-docs/openapi.yaml`.

## Deploying

How the API reaches staging and production, and how migrations, seeds, secrets and rollbacks work, is explained in the [deployment guide](docs/deploying.md).

Other repos' end-to-end tests run the API from a published image, `ghcr.io/canikwe/mybudee-api`. Its contract is in [docs/e2e-image.md](docs/e2e-image.md).

## Contributing

Pull requests are welcome. For major changes, please open an issue first to discuss what you would like to change.

## License

[GPL-3.0](https://choosealicense.com/licenses/gpl-3.0/)
