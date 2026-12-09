# Specs

Run the suite with:

```bash
bundle exec rspec
```

## Characterization specs

Specs under `spec/requests/` record how the API behaves **today**, before the Rails upgrade and the frontend rewrite. They check status codes and parsed JSON, not raw bytes. Rule IDs in test names (for example `RULE-021`) refer to the business rules catalogued for the modernization.

## `legacy_defect` tag

Some current behaviour is a known defect, such as a `null` username being able to log in. Those specs still assert today's behaviour, so the upgrade can't change it by accident, and are tagged `legacy_defect`:

```ruby
it 'logs in as the user whose username is NULL', :legacy_defect do
```

The security-hardening phase fixes each defect, changes the spec to assert the fixed behaviour, and removes the tag.

List them with:

```bash
bundle exec rspec --tag legacy_defect
```

## API docs

`bin/generate-api-docs` runs the suite with `OPENAPI=1` and writes a fresh `docs/api/openapi.yaml` from the request specs, which Swagger UI serves at `/api-docs`:

```bash
bin/generate-api-docs
```

A route is shown as needing a token when a spec gets a 401 from it without one, so give every protected route a spec like that. Specs tagged `openapi: false` are left out of the file. Specs tagged `committed_docs` check the committed file, so the script runs them after it writes the fresh one.

The file is meant for generating API clients too, so `spec/support/openapi.rb` adds what the specs can't show:

- **Operation IDs**, which clients use as method names, from `OPERATION_IDS`. A new route needs an entry there, or the `committed_docs` specs fail.
- **One named schema per resource** (`User`, `Contact`, `Reminder`, `Encounter`), with the fields its serializer sends. A response that has all of them points to the schema instead of repeating it.
- **Enums**, from `ENUMS`, such as a reminder's `period`. Add one when a field only takes certain values.
