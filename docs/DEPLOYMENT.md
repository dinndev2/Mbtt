# Production deployment on Render

MBTT's API runs as a native Ruby web service on Render, with a managed PostgreSQL database in Singapore. The Blueprint is `render.yaml`. Both services use Singapore to keep application-to-database latency low. The web service and database use paid plans: Render pre-deploy commands are available only on paid web services, and free Postgres expires after 30 days.

The Blueprint turns automatic deploys off because this repository does not yet have a verified passing main-branch CI gate. Deploy deliberately after reviewing a change and its checks.

## First provisioning

1. Push the repository to the connected Git provider, then create a Render Blueprint from it and select `render.yaml`. Confirm the web service and PostgreSQL database are both in Singapore and on the paid plans declared by the Blueprint.
2. In the web service environment, set `RAILS_MASTER_KEY` to the production Rails master key through Render's secret field. Do not commit the key. `DATABASE_URL` is populated from the Blueprint's managed database reference. The Blueprint also sets production mode, stdout logging, and static file serving.
3. Keep the web service from deploying while preparing the database. Open the managed PostgreSQL service's PSQL console and run this SQL as the database owner before the first application migration:

   ```sql
   CREATE SCHEMA IF NOT EXISTS solid_cache;
   CREATE SCHEMA IF NOT EXISTS solid_queue;
   CREATE SCHEMA IF NOT EXISTS solid_cable;
   CREATE EXTENSION IF NOT EXISTS postgis;
   ```

   The application primary database uses `public`; cache, queue, and cable each use their own schema in this same database. The extension is installed before migrations so its types and functions are available.
4. In the PostgreSQL console, confirm provisioning succeeded:

   ```sql
   SELECT PostGIS_version();
   SELECT schema_name FROM information_schema.schemata
   WHERE schema_name IN ('solid_cache', 'solid_queue', 'solid_cable')
   ORDER BY schema_name;
   ```

   Expect one PostGIS version result and all three schema names.
5. Confirm the master key is present, then manually deploy the web service. Render runs `bundle exec rails db:migrate` as its paid pre-deploy command before starting Puma.

## Verify each deployment

Copy the public hostname from the Render service dashboard after the first successful deployment. Record the actual verified hostname here and in the project README only after verification; it is intentionally not invented in this guide. Set `SERVICE_HOST` to that hostname only, without `https://` or a trailing slash.

Run these checks with that hostname:

```sh
SERVICE_HOST=your-service.onrender.com
curl -i "https://${SERVICE_HOST}/health"
curl -i "http://${SERVICE_HOST}/health"
```

The HTTPS request must return status 200 and the exact JSON body `{"status":"ok","database":"ok"}`. The HTTP request must redirect to HTTPS. The health response succeeds only after the API executes `SELECT 1` against its primary database; a database error returns status 503 and `{"status":"error","database":"error"}`. A healthy HTTP process alone is not sufficient.

In Render's PostgreSQL PSQL console, run `SELECT PostGIS_version();` after deploy as well. This checks that the production database has PostGIS enabled. Review the deployment and service logs for the migration result, Puma startup, and health check status. Health checks are configured for `/health` and their requests are silenced in production logs.

## Repeat deployment and operations

For each change, review the repository checks, deploy the intended commit manually in Render, and wait for the pre-deploy migration and service health check to succeed. Repeat both HTTPS and HTTP redirect checks above and query `SELECT PostGIS_version();` after changes to database provisioning or extensions. Verify the service dashboard is running and inspect logs if any step fails.

Open a production Rails console from the Render web service's shell using:

```sh
cd backend
bin/rails console -e production
```

The service root directory is `backend`, so run `bin/rails console -e production` directly in that shell if it already starts there. Use the production console only for deliberate, reviewed operations. Never paste credentials or the database URL into logs or documentation.

After the first deployment is verified, trigger a second manual deployment of the same or a reviewed later commit. Confirm migrations, service readiness, `/health`, HTTPS redirection, and PostGIS again. This exercises the repeat-deploy path independently of initial provisioning.

## Rollback

If a deploy fails, inspect the service and pre-deploy logs first. Revert the application change in source control and deploy the known-good commit. Render can redeploy an earlier successful deploy from the service dashboard; use this for application rollback, then confirm `/health` and HTTPS redirection. Database migrations may not be reversible or safe to roll back alongside the code. Keep migrations backward-compatible across the rollback window and restore database data from an appropriate backup if a migration changed stored data. Do not assume redeploying old code reverses a migration.

## Plan and data caveats

Render free web services spin down after 15 minutes without traffic, so the first request after inactivity can have a cold-start delay. Free Postgres expires after 30 days and is not suitable for durable production data. This deployment therefore uses paid service and database plans. Confirm the database's current retention and backup settings in Render before relying on it for production data.
