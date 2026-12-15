# Deploying the API

The API runs on Heroku as two apps in the `mybudee-api` pipeline:

| App | Environment | Stack | Database | Deployed by |
|---|---|---|---|---|
| `my-budee-backend-staging` | staging | heroku-24 | its own Postgres (Essential-0) | GitHub Actions, on every push to `staging` |
| `my-budee-backend` | production | heroku-18 (heroku-22 on its next build) | its own Postgres (Essential-0) | nothing yet, see below |

Both apps run `RAILS_ENV=production` and the same code. They differ only in their config vars. `APP_ENV` names the deploy (`staging` or `production`), and the code reads it through `AppEnv` (`app/lib/app_env.rb`).

To see what an app is running, open `GET /status` on it. It returns the environment, the commit and whether the database is up.

## How a commit reaches staging

1. A PR is merged into `staging`.
2. The CI workflow (`.github/workflows/ci.yml`) runs RSpec on the merge commit.
3. If RSpec passes, the **Deploy to staging** job runs `bin/deploy-heroku my-budee-backend-staging <commit>`. That script:
   - backs up the staging database, if the commit adds migrations the app hasn't run (see [Backups](#backups));
   - pushes the commit to the staging app, which builds it;
   - waits for Heroku's release phase, which runs `bin/rails db:migrate` (see the `Procfile`) before the new code takes traffic;
   - checks `GET /status` for about two minutes, until it reports the new commit;
   - if it never does, rolls the app back to the previous release and fails the job.

If RSpec fails, the deploy job doesn't run and staging keeps its current release. If the backup fails, the script stops before pushing, and staging also keeps its current release.

Deploys never cancel each other. A second merge waits for the running deploy to finish. Heroku's own automatic deploys are switched off on both apps, so only this job deploys staging.

## How a commit reaches production

It doesn't yet. Production keeps running the code it was last deployed with until it moves to a supported stack (#74). Merging `staging` into `main` runs CI but deploys nothing.

This guide will be updated when #74 adds production deploys. They will use the same script, so production gets the same backup before migrations.

## Migrations

Migrations run in the release phase, before the new code takes traffic. If a migration fails, the release fails and the app keeps running its previous release.

During a deploy, the old code keeps running against the new schema until the new release is up. Every migration must therefore work with the code before it as well as the code after it. Adding a table, or a column that is nullable or has a default, is safe in one deploy.

Renaming or removing a column is not: the old code would fail as soon as the migration ran. Spread a rename over five deploys (expand, then contract), so every release stays safe to roll back to:

1. **Add the column.** Add the new column, and change the code to write to both columns while it still reads the old one. Deploy.
2. **Backfill.** In a later deploy, once every running process writes both columns, copy the old column into the new one for existing rows. Backfilling any earlier would miss writes from the old code.
3. **Switch reads.** Change the code to read the new column, and keep writing both. Deploy. Rolling back to a release that reads the old column is still safe, because the old column stays current.
4. **Stop using the old column.** Once you won't roll back past step 3, stop writing the old column and add it to `self.ignored_columns` in the model, so Rails stops caching it. Deploy.
5. **Drop the old column.** Once no release you might roll back to uses it, remove it in a later deploy.

To remove a column without replacing it, only steps 4 and 5 apply.

### Checking that migrations can be reversed

CI runs `bin/check-migrations` on every PR and push. It checks only the migrations added since the base commit, because several 2019–2020 migrations use `change_column` and can't be reversed. Starting from the base branch's schema, it:

1. runs each new migration, oldest first;
2. checks that the result matches the committed `db/schema.rb`;
3. reverses them newest first, checking that each one restores the schema from before it ran;
4. runs them all again.

If any step fails, CI fails and names the migration. A PR that adds no migrations passes without running anything.

To run it locally against the test database, which it empties:

```bash
bin/check-migrations origin/staging
```

## Seeding staging

To load the test accounts into staging:

```bash
heroku run bin/rails db:seed -a my-budee-backend-staging
```

`db/seeds.rb` **deletes every user, contact and reminder** before it creates the test data. Only run it when losing staging's data is fine.

Seeds never run on production. `db/seeds.rb` and `spec/e2e/seed.rb` both stop without changing anything when `APP_ENV` is `production`, or when it isn't set and Rails runs in production.

## Rolling back

A failed `/status` check rolls staging back by itself. To roll back by hand, find the release to return to and roll back to it:

```bash
heroku releases -a my-budee-backend-staging
heroku rollback v<number> -a my-budee-backend-staging
```

A rollback restores the previous code and config vars. **It doesn't undo migrations.** The database keeps the newer schema, and the release phase runs `db:migrate` again, which changes nothing. That's safe as long as migrations follow the expand-and-contract rule above, so the usual fix is to leave the schema alone and deploy a fix.

Migrations aren't reversed automatically, on purpose. Reversing one can delete data: undoing an added column drops it, along with everything written to it since the deploy. A migration that fails doesn't need reversing: Postgres runs each migration in its own transaction, so the failed one changes nothing and Heroku keeps the previous release. Earlier migrations in the same deploy stay applied, though, while the previous code keeps running. That's safe when each migration follows the rules above. A migration with `disable_ddl_transaction!` has no transaction and can stop halfway, so check the schema by hand if one fails.

If the newer schema itself is the problem, reverse the migrations by hand **before** rolling back the code, because only the new release has the code that reverses them. Take a backup first, and put the app in maintenance mode so nothing writes to the database while the schema and code don't match:

```bash
heroku pg:backups:capture -a my-budee-backend-staging
heroku maintenance:on -a my-budee-backend-staging
heroku run bin/rails db:rollback STEP=<number of migrations> -a my-budee-backend-staging
heroku rollback v<number> -a my-budee-backend-staging
heroku maintenance:off -a my-budee-backend-staging
```

Then check that `GET /status` reports the old commit and a working database.

## Backups

`bin/deploy-heroku` captures a backup before any deploy that adds migrations. It compares `db/migrate` in the new commit with the commit the app runs now, which it reads from the current release on Heroku. If it can't tell which commit that is, it takes the backup anyway. The deploy log names the backup, for example `Backing up DATABASE to b003... done`. Deploys without new migrations take no backup.

The Essential plans keep 5 manual backups. Each new capture deletes the oldest one, so after a few deploys with migrations, older backups are gone. To keep one, download it first:

```bash
heroku pg:backups -a my-budee-backend-staging
heroku pg:backups:download b003 -a my-budee-backend-staging
```

Restoring a backup **deletes everything in the database** and replaces it with the backup, including anything written since it was taken. Only restore when losing those writes is better than keeping the current data, for example after a migration that destroyed data. Roll the code back first, so the app runs code that matches the restored schema, and put the app in maintenance mode while you restore:

```bash
heroku maintenance:on -a my-budee-backend-staging
heroku rollback v<number> -a my-budee-backend-staging
heroku pg:backups:restore b003 DATABASE_URL -a my-budee-backend-staging
heroku maintenance:off -a my-budee-backend-staging
```

## Which sites can call the API

Browsers may call an app only from the sites in its `CORS_ALLOWED_ORIGINS` config var, a comma-separated list of origins:

| App | `CORS_ALLOWED_ORIGINS` |
|---|---|
| `my-budee-backend-staging` | `https://staging--my-budee.netlify.app` |
| `my-budee-backend` | `https://my-budee.netlify.app` |

It's set with Terraform (see [Changing the Heroku setup](#changing-the-heroku-setup)), not by hand. An app without it won't start, so a deploy to an app that lacks it fails the `/status` check and rolls back. Local servers, RSpec and the E2E image don't run in production, so they also allow any `http://localhost` or `http://127.0.0.1` port.

Both apps redirect HTTP requests to HTTPS, except `GET /status`.

## Secrets

Values are never stored in the repo or in Terraform. Each one is set by hand.

| Secret | Where it lives | Used for |
|---|---|---|
| `RAILS_MASTER_KEY` | Heroku config var on each app (`heroku config:set`) | Decrypts `config/credentials.yml.enc`, which holds the JWT secret. The app won't start without it. |
| `DATABASE_URL` | Heroku config var on each app, set by the Postgres add-on | The app's own database. The app won't start without it. |
| `HEROKU_API_KEY` | GitHub Environment `staging` on this repo (`gh secret set --env staging`) | The deploy job's Heroku token. Only workflows on the `staging` branch can read it. |
| `RAILS_MASTER_KEY` | GitHub repository secret | CI decrypts the credentials to run the tests. |

The deploy token and Terraform's token are separate Heroku authorizations. Revoke or rotate each one on its own.

A separate `JWT_SECRET` per app, read from the environment instead of the credentials, is planned in #57.

## Changing the Heroku setup

The apps, pipeline, databases, config vars that aren't secret, dyno metadata and dyno formation are defined with Terraform in the `heroku/` folder of [canikwe/github-config](https://github.com/canikwe/github-config).

Its state is a local `terraform.tfstate` in that folder. Git ignores it, and it's never committed. The state is secret: it holds every config var, including `RAILS_MASTER_KEY` and the database URLs. For that reason, Terraform for Heroku runs from one machine only, until the state moves to HCP Terraform. Running it from a second machine would start from an empty state and try to create apps that already exist.

The production app and its database have `prevent_destroy` set, so Terraform refuses any change that would delete them. Take a backup (`heroku pg:backups:capture -a my-budee-backend`) before any apply that touches production.

To make a change:

```bash
cd heroku
terraform plan
terraform apply
```

The Heroku provider reads its token from `HEROKU_API_KEY` or the Heroku CLI login. A plan straight after an apply should report no changes.
