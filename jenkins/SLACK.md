# Results in Slack (optional)

Without this, the pipeline works the same and sends nothing to Slack.

1. Create a channel named `ci` in your Slack workspace.
2. [Create the app](https://api.slack.com/apps?new_app=1&manifest_json=%7B%22display_information%22%3A%7B%22name%22%3A%22Shop%20Jenkins%22%2C%22description%22%3A%22Results%20of%20the%20shop-microservices-cicd%20pipeline%22%7D%2C%22features%22%3A%7B%22bot_user%22%3A%7B%22display_name%22%3A%22jenkins%22%2C%22always_online%22%3Afalse%7D%7D%2C%22oauth_config%22%3A%7B%22scopes%22%3A%7B%22bot%22%3A%5B%22chat%3Awrite%22%5D%7D%7D%2C%22settings%22%3A%7B%22org_deploy_enabled%22%3Afalse%2C%22socket_mode_enabled%22%3Afalse%2C%22token_rotation_enabled%22%3Afalse%7D%7D): choose the workspace, then **Create**. It can only post messages.
3. Click **Install to Workspace**, then **Allow**.
4. In the channel, type `/invite @jenkins`.
5. Copy the token from **OAuth & Permissions** > **Bot User OAuth Token**, then run:

   ```bash
   make slack   # asks for the channel and the token, and sends a test message
   make setup   # restarts Jenkins with them
   ```

The token stays in `jenkins/.env`, which Git ignores. If it leaks, revoke it on the same **OAuth & Permissions** page.
