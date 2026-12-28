# Tests on each branch and pull request (optional)

Without this, Jenkins only builds `main`.

1. Open [GitHub > Fine-grained tokens](https://github.com/settings/personal-access-tokens/new).
2. **Repository access:** only this repository.
3. **Repository permissions:**
   - Commit statuses: **Read and write**
   - Contents: **Read-only**
   - Pull requests: **Read-only**
4. Generate the token, copy it, then run:

   ```bash
   make github   # asks for the token and checks its permissions
   make setup    # restarts Jenkins with it
   ```

Jenkins then has a second job, `shop-branches`. It looks for new commits every 2 minutes, tests them, and shows the result next to the commit on GitHub.

- **It never publishes or deploys.** Only `shop-pipeline` does, from `main`.
- **Pull requests from forks are not built**, because the repository is public and the builds run on this PC.

The token stays in `jenkins/.env`, which Git ignores. If it leaks, delete it on the same GitHub page.
