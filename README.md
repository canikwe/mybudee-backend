# myBudee | Backend

myBudee is a web application written with a React-Redux frontend and a Rails API backend. It authorizes the user and sends back a token using JWT, authenticates users through BCrypt, and sends user-specific database information through serialization and custom methods.

## The original 2019 version

This demo video shows myBudee as it was first built in 2019, before the app was modernized.

[myBudee demo (2019)](https://youtu.be/q1ODMvxXRG0)

## Installation

Please note, this application requires both the front and backend. Click [here](https://github.com/canikwe/mybudee-frontend) for instructions on installing and setting up the frontend. **Please follow all backend instructions _before_ proceeding with frontend installation**

### Ruby Version

Please check your Ruby version by typing `ruby -v` in your terminal prior to installing the application:

- Ruby 2.7.7
- Rails 5.2.3

Click [here](https://www.ruby-lang.org/en/documentation/installation/) for more information on installing Ruby and [here](https://guides.rubyonrails.org/v5.0/getting_started.html#installing-rails) for more information on installing Rails.

### Gem Installation

myBudee uses Ruby gems for data serialization, authorization, and authentication. Please use [Bundler](https://bundler.io/) to manage this application's gems.

To start, please clone or download the repository to your computer. If you are already in your computer's terminal, cd into the directory. If you are in your computer's Finder or Explorer, right-click and select an option to open the directory in your terminal.

**Make sure you are in the mybudee-backend directory before proceeding to the next step.**

Type `bundle install` to install all Ruby gems and dependencies.

### Database Creation

Head over to [PostgresSQL](https://www.postgresql.org/) to download the database this application uses.

Next, run the following commands in the terminal to set up the local myBudee database:

```bash
rails db:create
rails db:migrate
rails db:seed
```

### Database Initialization

Type `rails s` to start the server. You should be hosting the development server on **localhost:3000**.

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
