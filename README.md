# Medusa RLS POC

**PostgreSQL Row Level Security (RLS) Proof of Concept for Medusa.js 2.x**

Multi-tenant data isolation at the database level - automatic filtering without code changes.

---

## 🚀 Quick Start

```bash
# 1. Install dependencies (applies patch automatically)
yarn install

# 2. Run RLS migration
yarn medusa db:migrate

# 3. Create RLS database user (run as superuser)
yarn seed:rls-user

# 4. Update .env with the new user
# DATABASE_URL=postgresql://medusa_app_user:medusa_app_password@localhost:5432/medusa-medusa-rls-poc

# 5. Start server
yarn dev

# 6. Run tests
yarn test:rls-products
```

---

## 📁 Project Structure

```
medusa-rls-poc/
├── patches/
│   └── @medusajs+framework+2.10.1.patch    # RLS hooks for database connections
├── src/
│   ├── api/
│   │   └── middlewares.ts                   # Registers tenant middleware globally
│   ├── modules/
│   │   └── tenant-context/
│   │       ├── index.ts                     # Module definition
│   │       ├── middleware.ts                # Extracts x-tenant-id, stores in AsyncLocalStorage
│   │       ├── service.ts                   # Required for migrations
│   │       └── migrations/
│   │           └── Migration20251201120000.ts  # Creates RLS policies on 44+ tables
│   └── scripts/
│       ├── seed.ts                          # Demo data seeding
│       └── seed-rls-user.ts                 # Creates non-superuser for RLS
└── integration-tests/
    └── http/
        └── tenant-context/
            ├── rls-customers-api.spec.ts    # Customer isolation tests
            ├── rls-products-api.spec.ts     # Product isolation tests
            └── rls-patch.spec.ts            # Patch & middleware tests
```

---

## 🔧 How It Works

### Request Flow

```
1. HTTP Request → x-tenant-id: "abc-123"
           ↓
2. Middleware → AsyncLocalStorage.run({ tenantId: "abc-123" })
           ↓
3. Patch → connection.query("SET app.current_tenant = 'abc-123'")
           ↓
4. Application → SELECT * FROM product;
           ↓
5. PostgreSQL RLS → Automatically adds: WHERE tenant_id = 'abc-123'
           ↓
6. Response → Only tenant "abc-123" data returned
```

### Key Components

| Component         | Purpose                                                     |
| ----------------- | ----------------------------------------------------------- |
| **Middleware**    | Extracts `x-tenant-id` header, stores in AsyncLocalStorage  |
| **Patch**         | Hooks into Knex, sets `app.current_tenant` session variable |
| **Migration**     | Creates RLS policies on all tables                          |
| **Non-superuser** | Required! RLS is bypassed for PostgreSQL superusers         |

---

## 🛠️ Setup & Installation

### Step 1: Create Non-Superuser (Required!)

**CRITICAL**: RLS is bypassed for superusers. Use the seed script:

```bash
# Run as superuser (default DATABASE_URL)
yarn seed:rls-user
```

Or manually:

```sql
CREATE USER medusa_app_user WITH PASSWORD 'medusa_app_password';
GRANT ALL PRIVILEGES ON DATABASE "medusa-medusa-rls-poc" TO medusa_app_user;
GRANT ALL ON SCHEMA public TO medusa_app_user;
GRANT ALL ON ALL TABLES IN SCHEMA public TO medusa_app_user;
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO medusa_app_user;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON TABLES TO medusa_app_user;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON SEQUENCES TO medusa_app_user;
```

### Step 2: Update .env

```bash
DATABASE_URL=postgresql://medusa_app_user:medusa_app_password@localhost:5432/medusa-medusa-rls-poc
```

### Step 3: Run Migration

```bash
yarn medusa db:migrate
```

### Step 4: Verify Installation

```bash
# Check patch is applied
grep -c "RLS_PATCH" node_modules/@medusajs/framework/dist/database/pg-connection-loader.js
# Should return > 0

# Check RLS is enabled
psql $DATABASE_URL -c "SELECT * FROM check_rls_status() LIMIT 5;"

# Check you're NOT superuser
psql $DATABASE_URL -c "SELECT current_user, usesuper FROM pg_user WHERE usename = current_user;"
# Should show: medusa_app_user | f
```

---

## 🧪 Testing

### Run Tests

```bash
# Product isolation tests
yarn test:rls-products

# Customer isolation tests
yarn test:rls-customers

# Patch & middleware tests
yarn test:rls-patch
```

### Test Coverage

| Test                 | What it verifies                                      |
| -------------------- | ----------------------------------------------------- |
| **INSERT**           | Products created with tenant_id from session variable |
| **SELECT isolation** | Tenant 1 sees only Tenant 1 data                      |
| **Admin mode**       | No x-tenant-id → sees all data                        |
| **Invalid UUID**     | Returns 400 Bad Request                               |

### Manual Testing

```bash
# Start server
yarn dev

# Create product for Tenant 1
curl -X POST http://localhost:9000/admin/products \
  -H "x-tenant-id: a3f7c8e2-9b4d-4a6f-8c3e-7d2f1b5a9c4e" \
  -H "Authorization: Basic YOUR_SECRET_KEY" \
  -H "Content-Type: application/json" \
  -d '{"title": "Tenant 1 Product", "status": "published"}'

# List products for Tenant 1 (should see only Tenant 1 products)
curl http://localhost:9000/admin/products \
  -H "x-tenant-id: a3f7c8e2-9b4d-4a6f-8c3e-7d2f1b5a9c4e" \
  -H "Authorization: Basic YOUR_SECRET_KEY"

# List ALL products (admin mode - no tenant header)
curl http://localhost:9000/admin/products \
  -H "Authorization: Basic YOUR_SECRET_KEY"
```

---

## 🔧 Troubleshooting

### Problem: RLS not filtering (seeing all data)

**Cause**: Using PostgreSQL superuser.

```bash
# Check if you're superuser
psql $DATABASE_URL -c "SELECT current_user, usesuper FROM pg_user WHERE usename = current_user;"

# If usesuper = t, switch to medusa_app_user
```

### Problem: No [RLS_PATCH] logs in server output

**Cause**: Patch not applied.

```bash
# Reapply patch
yarn postinstall

# Verify
grep -c "RLS_PATCH" node_modules/@medusajs/framework/dist/database/pg-connection-loader.js
```

### Problem: Migration fails

**Cause**: Running migration as non-superuser.

```bash
# Run migrations with superuser
DATABASE_URL=postgresql://postgres:postgres@localhost:5432/medusa-medusa-rls-poc yarn medusa db:migrate
```

### Debug SQL

```sql
-- Check RLS status
SELECT * FROM check_rls_status();

-- Test RLS manually
BEGIN;
SELECT set_config('app.current_tenant', 'a3f7c8e2-9b4d-4a6f-8c3e-7d2f1b5a9c4e', false);
SELECT id, title, tenant_id FROM product;
ROLLBACK;

-- Check policies
SELECT tablename, policyname FROM pg_policies WHERE schemaname = 'public' LIMIT 10;
```

---

## 📋 Available Scripts

| Script                    | Description                  |
| ------------------------- | ---------------------------- |
| `yarn dev`                | Start development server     |
| `yarn build`              | Build for production         |
| `yarn seed`               | Seed demo data               |
| `yarn seed:rls-user`      | Create non-superuser for RLS |
| `yarn test:rls-products`  | Run product isolation tests  |
| `yarn test:rls-customers` | Run customer isolation tests |
| `yarn test:rls-patch`     | Run patch & middleware tests |
| `yarn postinstall`        | Apply framework patch        |

---

## ⚠️ Important Notes

1. **Non-superuser required** - RLS is bypassed for PostgreSQL superusers
2. **Patch applies to @medusajs/framework** - Re-run `yarn postinstall` after updating dependencies
3. **Admin mode** - Without `x-tenant-id` header, all data is visible (for admin dashboards)
4. **UUID format** - Tenant IDs must be valid UUIDs

---

## 📚 Key Files

- `patches/@medusajs+framework+2.10.1.patch` - RLS hooks
- `src/modules/tenant-context/middleware.ts` - Tenant extraction
- `src/modules/tenant-context/migrations/Migration20251201120000.ts` - RLS policies
- `src/api/middlewares.ts` - Global middleware registration
- `src/scripts/seed-rls-user.ts` - Database user setup
