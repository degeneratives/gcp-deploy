# Google Cloud deploys for degeneratives projects

## Deploy to Google Cloud on every push to main

`.github/workflows/cloud-run.yml` is a reusable workflow. It signs in to Google Cloud with Workload Identity
Federation, so no keys are stored anywhere, and runs the calling repo's deploy script.

**One-time setup** (already done for the shared project): in Cloud Shell, as a project owner,

```bash
git clone https://github.com/degeneratives/gcp-deploy && cd gcp-deploy && ./bootstrap-gcp.sh PROJECT_ID degeneratives
```

Only pushes to `main` in this organization can deploy. The deployer has Owner on the project, so anyone who can
push to `main` here can change that project.

**In a project:** add `scripts/deploy-cloudrun.sh` (takes `PROJECT REGION`) and `.github/workflows/deploy.yml`:

```yaml
name: Deploy
on: { push: { branches: [main] }, workflow_dispatch: {} }
jobs:
  deploy:
    permissions: { contents: read, id-token: write }
    uses: degeneratives/gcp-deploy/.github/workflows/cloud-run.yml@main
    with:
      project: PROJECT_ID
      wif_provider: projects/PROJECT_NUMBER/locations/global/workloadIdentityPools/github/providers/github
      service_account: gh-deployer@PROJECT_ID.iam.gserviceaccount.com
```

Apps in the shared project sit behind Google sign-in (Identity-Aware Proxy); the organization forbids public Cloud Run services.

This repository is private, so its Actions access setting must allow other repositories in the organization to use
its workflows (Settings, Actions, General, Access: "Accessible from repositories in the 'degeneratives' organization").
