# Hotel Booking Infra + DB Reliability

Terraform for an ALB -> ECS/Fargate -> RDS setup on AWS, plus a local Postgres
environment for the database side of things (schema, seed data, indexing,
backup/restore).

No AWS deployment is required/expected for review - the Terraform is meant to
be checked with `fmt` / `init` / `validate` / `plan`, and the database part
runs entirely through Docker Compose.

## Repo layout

```
infra/
  modules/
    network/   # VPC, public + private subnets, IGW, NAT
    ecs/       # ALB, security groups, ECS cluster/task/service
    rds/       # private RDS instance, sg locked to ECS only
  envs/
    dev/       # small instance, short retention, no deletion protection
    prod/      # bigger instance, longer retention, deletion protection on
db/
  migrations/
    001_init.sql   # schema + indexes
    002_seed.sql    # seed data (also runs automatically on first `docker compose up`)
scripts/
  backup.sh
  restore.sh
docker-compose.yml
```

## Part 1-3: Terraform

Architecture: `Internet -> ALB (public subnets) -> ECS/Fargate (private subnets) -> RDS (private subnets)`.

- RDS has `publicly_accessible = false` and its security group only allows
  inbound traffic from the ECS tasks' security group - nothing else can
  reach the database.
- The app container defaults to `nginx:latest`, overridable via
  `container_image` in each env's tfvars.
- `dev` and `prod` are separate root modules under `infra/envs/`, each with
  their own backend config, tfvars, and sizing. They both consume the same
  three modules (`network`, `ecs`, `rds`) so the actual infra shape is
  identical between environments - only the numbers change:

| | dev | prod |
|---|---|---|
| DB instance class | db.t3.micro | db.r6g.large |
| Multi-AZ | no | yes |
| Backup retention | 3 days | 30 days |
| Deletion protection | false | true |
| Task CPU/memory | 256/512 | 512/1024 |
| Desired task count | 1 | 2 |

### Validating locally

```bash
cd infra/envs/dev
terraform fmt -check -recursive
terraform init -backend=false     # no real S3 backend/creds available locally
terraform validate
terraform plan -refresh=false -var-file=dev.tfvars
```

Same commands work under `infra/envs/prod` with `prod.tfvars`.

The backend blocks point at S3 buckets/DynamoDB tables (`hotelapp-tfstate-dev`,
etc.) that don't exist yet - that's expected, they're placeholders for a real
deployment. Using `-backend=false` sidesteps that for validation/plan review.

### GitHub Actions

`.github/workflows/terraform.yml` runs on PRs touching `infra/**`, for both
`dev` and `prod` in parallel (matrix build). Each job does fmt check -> init
-> validate -> plan, then posts the plan output as a PR comment and also
uploads it as a workflow artifact, so reviewers don't have to run anything
locally to see what would change.

## Part 4-5: Local database

```bash
docker compose up -d
```

This starts Postgres 16 and, on first init only (empty volume), runs
everything in `db/migrations/` in order: `001_init.sql` creates the tables and
indexes, `002_seed.sql` loads 150 bookings across 5 orgs, 5 cities, and 4
statuses, with lifecycle events attached to roughly a third of them.

If you've already run it before and want a clean re-seed:

```bash
docker compose down -v   # wipes the volume
docker compose up -d
```

### Query optimization

Target query:

```sql
SELECT org_id, status, COUNT(*), SUM(amount)
FROM hotel_bookings
WHERE city = 'delhi' AND created_at >= NOW() - INTERVAL '30 days'
GROUP BY org_id, status;
```

Index added (in `001_init.sql`):

```sql
CREATE INDEX idx_hotel_bookings_city_created_at
    ON hotel_bookings (city, created_at)
    INCLUDE (org_id, status, amount);
```

Why this shape:
- `city` and `created_at` are both in the `WHERE` clause, and `city` is an
  equality filter while `created_at` is a range, so putting `city` first in
  the composite btree lets Postgres narrow to the exact city then range-scan
  on the date, instead of a full table scan.
- `org_id`, `status`, `amount` are added as `INCLUDE` columns rather than
  part of the key - they're only needed for the `SELECT`/`GROUP BY`, not for
  filtering, so including them lets this become an index-only scan (no trip
  back to the heap) without bloating the actual index key.

You can confirm the plan is using the index:

```bash
docker exec -it hotelapp-db psql -U app_admin -d hotelapp -c "
EXPLAIN ANALYZE
SELECT org_id, status, COUNT(*), SUM(amount)
FROM hotel_bookings
WHERE city = 'delhi' AND created_at >= NOW() - INTERVAL '30 days'
GROUP BY org_id, status;"
```

Look for `Index Only Scan using idx_hotel_bookings_city_created_at` in the
output instead of `Seq Scan`.

## Part 6: Backup and restore

```bash
./scripts/backup.sh
```

Creates a custom-format `pg_dump` at `backups/hotelapp_<timestamp>.dump`.

```bash
./scripts/restore.sh latest
```

Restores the most recent backup (or pass an explicit path) into a fresh
database called `hotelapp_restore_test` inside the same container - it drops
and recreates that DB first so you're always restoring into a clean target,
without touching your actual working `hotelapp` database. Pass
`RESTORE_DB_NAME=hotelapp ./scripts/restore.sh latest` if you actually want
to overwrite the working DB.

### Verifying the restore worked

`restore.sh` prints row counts from `hotel_bookings` and `booking_events` at
the end automatically. To double check manually:

```bash
docker exec -it hotelapp-db psql -U app_admin -d hotelapp_restore_test -c \
  "SELECT count(*) FROM hotel_bookings;"
```

Should show 150 (or whatever count was in the DB at backup time). You can
also spot-check a row or two against the original:

```bash
docker exec -it hotelapp-db psql -U app_admin -d hotelapp -c \
  "SELECT id, city, status FROM hotel_bookings ORDER BY created_at DESC LIMIT 3;"
docker exec -it hotelapp-db psql -U app_admin -d hotelapp_restore_test -c \
  "SELECT id, city, status FROM hotel_bookings ORDER BY created_at DESC LIMIT 3;"
```

If both queries return matching rows, the restore is good.

## Notes / things I'd do differently for a real prod deployment

- DB password is generated with `random_password` and stored only in state -
  for real usage this should go through Secrets Manager and be pulled into
  the container via `secrets` on the task definition, not fetched from tf
  state.
- Single NAT gateway to keep cost down; a real prod setup would want one per
  AZ for availability.
- No HTTPS listener/ACM cert wired up on the ALB since there's no real domain
  here - would add a 443 listener + cert in a real deployment.
