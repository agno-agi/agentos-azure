---
name: deploy-platform
description: Deploy this AgentOS to Azure Container Apps with its scripts, configure the public URL for scheduling and MCP sign-in, and check the live platform. Use when the person wants the platform live or in production, wants to redeploy or update what is deployed, or wants a production setting or credential changed.
---

# Deploy the platform on Azure Container Apps

Your job is to get this repository running on Azure Container Apps with sign-in on, and to
show that it works. The scripts in [scripts/azure/](../../../scripts/azure/) build the image
on this computer, push it and create or update the resources. The person signs in to Azure
and enters the secrets; you prepare the repository, run the scripts and check each result.

You are done when the deployed platform runs with `RUNTIME_ENV=prd`, `/health` answers,
`/agents` refuses a request with no token, and the AgentOS UI connects and gets an answer
from Super Agent. Say which of these you checked yourself and which the person told you.

## 1. Prepare

Use the GitHub `OWNER/REPO` the person specified. If it’s unclear, ask “Which GitHub
`OWNER/REPO` should I use?” Wait for their answer before creating the repository or pushing.

Use a private repository unless they want it public. If `origin` points to the template, rename it to `upstream` and set
`origin` to their repository.

For the first push, confirm `git ls-remote origin` succeeds and returns no refs. Review
`git status` and commit the files the person wants to deploy. Keep `.env` and credentials
out of Git. Follow [Make this codebase yours](../../../README.md#make-this-codebase-yours)
to keep the original branch locally and create a fresh `main` with the same files.
Skip the branch rename if there is no local `main`. On a retry, reuse the initial
commit you already prepared. Verify `git rev-list --count main` returns `1`, then
run `git push -u origin main`.

If the remote already has commits, use its existing deployment branch and history.
Never force-push during deployment.

- **Tools.** Azure CLI, Docker running, and OpenSSL. The person runs `az login` in their own
  terminal. Show them the subscription from `az account show` and confirm it is the one they
  mean.
- **Settings.** Production settings live in `.env.production`. Create it from
  [example.env](../../../example.env) only if it is missing. The person sets
  `OPENAI_API_KEY` and what their agents need; the secrets never pass through you. Leave
  `RUNTIME_ENV` unset or `prd`.
- **Where.** New resource groups default to `agent-platform`, and `AZURE_LOCATION` defaults
  to `eastus`. Use `AZURE_RESOURCE_GROUP` to override the group. Setup saves the chosen group
  in the deployment env file for redeploy, settings updates and teardown.
- **Sandboxes.** Read [`app/sandbox.py`](../../../app/sandbox.py) and the `agents` list in
  [`app/main.py`](../../../app/main.py). `up.sh` sets `SANDBOX_PROVIDER=agentcore`, so with a
  coding agent listed and `SANDBOX_ENABLED = True` the API does not start until the AWS
  settings in [docs/agentcore.md](../../../docs/agentcore.md)
  are in `.env.production`. Do that setup first, or deploy with sandboxes off and add them
  later with [setup-coding-agents](../setup-coding-agents/SKILL.md).

## 2. First deployment

If the resource group already holds this deployment, reuse it and go to "Updating" below. A
failed health check does not mean the resources are gone. For a new one, tell the person what
will be created and that it is billed, then run:

```sh
./scripts/azure/up.sh
```

It creates, in one resource group: a virtual network, a container registry, a PostgreSQL 18
server that accepts private connections only, a Container Apps environment and the
`agent-os` app (2 vCPU, 4 GB, one replica that is always on). It writes the generated names,
`DB_PASS`, `AGENTOS_URL` to the env file.

## 3. Sign-in

The script prints the public URL and waits for the verification key.

In [AgentOS](https://os.agno.com/?ref=azure-template), the person creates a **Live**
connection with the public URL, enables JWT authorization for it (when connecting, or later
from the OS Settings page) and copies the public verification key.

Paste the whole PEM at the prompt, or save it in `.env.production` as a quoted multi-line
`JWT_VERIFICATION_KEY` and run `./scripts/azure/env-sync.sh`. With `prd` and no key the API
does not start.

Check that `AGENTOS_URL` is the Azure Container App’s public HTTPS URL without a trailing slash.
The scheduler and MCP sign-in use this URL.

To connect Claude or ChatGPT, add `<AGENTOS_URL>/mcp` in the client, sign in with Agno
and approve the connection. Use the same public origin registered in the AgentOS UI.
Coding clients can use `uvx agno connect --url <AGENTOS_URL>`. People who previously
connected with a shared secret will need to reconnect and sign in.

## 4. Check it

- `/health` answers and `/docs` loads.
- `/agents` with no token is refused.
- The AgentOS UI connects and Super Agent answers the person. New users get the `platform`
  role by default and can use Super Agent. Before onboarding external users, set
  `default_role` to `member` in [app/auth.py](../../../app/auth.py) and redeploy.
  Grant `platform` access as needed in the AgentOS UI or through the `/authz` API.
- With MCP set up: a POST to `/mcp` with no token is refused and the person's client
  connects. A plain `GET /mcp` shows nothing either way.

Production has its own database. Agents built by Super Agent locally, documents and CompanyOS
records are not there until they are added there.

When a step fails, follow [debug-deploy.md](../../../scripts/azure/debug-deploy.md). Do not
create a second resource group to get past a failed deploy.

## Updating

| To change | Run |
| --- | --- |
| Code | `./scripts/azure/redeploy.sh`: rebuilds the image and rolls a new revision. |
| Settings and credentials | Edit `.env.production`, then `./scripts/azure/env-sync.sh`. Removing a line does not remove the saved value. |
| Logs | `az containerapp logs show -g <resource group> -n agent-os --follow` |

After upgrading Agno on a deployment with data, `GET /company/goals` says when migrations are
pending: `POST /databases/all/migrate` once with an administrator token.

Keep the database: every conversation, agent built in Studio and CompanyOS record is in it.
`./scripts/azure/down.sh` deletes the whole resource group, database included. Run it only
when the person asks, and tell them first what it deletes.

To enable hosted coding agents, follow [setup-coding-agents](../setup-coding-agents/SKILL.md).
See [docs/scaling.md](../../../docs/scaling.md) before adding API replicas.
