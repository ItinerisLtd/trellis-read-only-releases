# trellis-read-only-releases

[![GitHub tag](https://img.shields.io/github/tag/ItinerisLtd/trellis-read-only-releases.svg)](https://github.com/ItinerisLtd/trellis-read-only-releases/tags)
[![license](https://img.shields.io/github/license/ItinerisLtd/trellis-read-only-releases.svg)](https://github.com/ItinerisLtd/trellis-read-only-releases/blob/main/LICENSE)

Make each Trellis release read-only once it is deployed, to stop ordinary PHP writes to application code.

## The problem

On some hosts, such as Kinsta, PHP runs as the user that owns the release.
A vulnerable plugin can therefore write PHP files into the site.
The usual fix is to give the files to a different user, but that needs `sudo`, which these hosts do not provide.

## What this role does

After each deploy it removes write permission from the whole release, except the paths you list.

On its own, that would make later deploys fail:

- Trellis copies directories such as `vendor` from the current release with their permissions, so Composer could not update the read-only copies.
- Trellis deletes old releases near the end of each deploy, which it calls pruning, and it cannot delete a read-only release.

To prevent that, the role also:

1. Makes the copied directories writable before Composer runs.
2. Unlocks the old releases just before Trellis prunes them.
   The current release and the ones being kept stay locked.

**This is a guard, not a security boundary.**
PHP still owns the files, so it stops ordinary writes, not code that changes the permissions back first.

The site uses the new release for a short time before it is locked, while the last hooks run.
It is locked even if one of those hooks fails.
If the connection to the server drops in that time, or Trellis fails while pruning old releases, that release is never locked.
The next successful deploy replaces it with a locked one.

## Requirements

- Trellis [v1.15.0](https://github.com/roots/trellis/releases/tag/v1.15.0) (June 2022) or later.
- Bedrock, with `FS_METHOD` set to `direct` in `config/application.php`:

  ```php
  Config::define('FS_METHOD', 'direct');
  ```

  WordPress tests for direct file access by writing a temporary file.
  In a locked release that test fails, so without this setting WordPress falls back to FTP, and code that uses `WP_Filesystem` can cause a fatal error.

- Trellis's own [`wordpress_runtime_hardened`](https://roots.io/trellis/docs/security/#wordpress-runtime-hardening) setting left disabled, which is its default.
  It runs PHP as a different user, which already stops PHP writing to the release, so this role is redundant with it enabled.
- On a host without `sudo`, such as Kinsta, the `Reload php-fpm` task removed from Trellis's `roles/deploy/hooks/finalize-after.yml`.
  That task uses `sudo`, so deploys to these hosts fail on it, with or without this role.

## Installation

Add this role to `galaxy.yml`:

```yaml
# galaxy.yml
- src: itinerisltd.trellis_read_only_releases
  version: x.x.x # Check for latest version!
```

Or install it directly from GitHub, without Ansible Galaxy:

```yaml
# galaxy.yml
- name: itinerisltd.trellis_read_only_releases
  src: https://github.com/ItinerisLtd/trellis-read-only-releases
  scm: git
  version: <commit hash> # x.x.x
```

Use the full commit hash of the [latest release](https://github.com/ItinerisLtd/trellis-read-only-releases/releases), because a tag can be moved.
Keep the `name` as it is, because the hook paths use it.

Then install it:

```bash
trellis galaxy install
```

## Usage

Before you enable the lock, set `FS_METHOD` to `direct` in Bedrock's `config/application.php`, as shown in [Requirements](#requirements).

Add the role to three hooks, in this order:

```yaml
# group_vars/all/deploy-hooks.yml
# Learn more on https://roots.io/trellis/docs/deployments/#hooks
deploy_build_after:
  - "{{ playbook_dir }}/vendor/roles/itinerisltd.trellis_read_only_releases/tasks/unlock-copied-directories.yml"
  - "{{ playbook_dir }}/roles/deploy/hooks/build-after.yml"
  - "{{ playbook_dir }}/deploy-hooks/build-after.yml"

deploy_finalize_before:
  - "{{ playbook_dir }}/roles/deploy/hooks/finalize-before.yml"
  - "{{ playbook_dir }}/vendor/roles/itinerisltd.trellis_read_only_releases/tasks/unlock-previous-releases.yml"

deploy_finalize_after:
  - "{{ playbook_dir }}/vendor/roles/itinerisltd.trellis_read_only_releases/tasks/run-hooks-then-lock.yml"

trellis_read_only_releases_lock_before:
  - "{{ playbook_dir }}/roles/deploy/hooks/finalize-after.yml"
```

The order matters:

- `unlock-copied-directories.yml` goes before Trellis's `build-after.yml`, which runs Composer.
  Composer needs to update the copied `vendor` directory, and the deploy fails if it is still read-only.
- `unlock-previous-releases.yml` goes last, so nothing is unlocked if Trellis's `finalize-before.yml` fails.
- `run-hooks-then-lock.yml` goes first in `deploy_finalize_after`.
  If a hook before it fails, the deploy stops and the release is never locked.
  Move your existing `deploy_finalize_after` entries, including other roles, to `trellis_read_only_releases_lock_before`.
  Hooks after it can only write to the writable paths.
  `deploy_after` hooks also run after the lock, so the same limit applies to them.

List the paths PHP must write to inside the release **before** enabling the lock, because there are none by default.
If your site uses Acorn, see [Acorn](#acorn).

```yaml
# group_vars/all/main.yml
trellis_read_only_releases_writable_paths:
  - storage/example
```

Then enable the lock for each environment that needs it, starting with staging:

```yaml
# group_vars/staging/main.yml
trellis_read_only_releases_enabled: true
```

Two mistakes give no error:

- **Setting a hook variable replaces Trellis's default list.**
  Keep Trellis's own `roles/deploy/hooks/` files in the lists, as above.
  If you also set `deploy_build_before`, keep its default entry too.
- **Trellis skips a hook file that does not exist.**
  Check that each file's task appears in the output of your first deploy with the lock enabled:

  | File | Task to look for | If it is missing |
  | --- | --- | --- |
  | `unlock-copied-directories.yml` | `Check the copied directories` | Composer fails on the next deploy |
  | `unlock-previous-releases.yml` | `Find the previous releases` | A later deploy fails while pruning, after the site has switched to the new release |
  | `run-hooks-then-lock.yml` | `Remove write permission from the release`, not skipped | The release is not locked |
  | `roles/deploy/hooks/finalize-after.yml` | `Update WP database` | Trellis's own final steps, such as the database update, do not run |

## Acorn

This applies if your site uses [Acorn](https://roots.io/acorn/), which includes Sage themes.

By default, Acorn stores its compiled views and package manifest in `cache/acorn` inside the WordPress content directory, which is `web/app/cache/acorn` in Bedrock.
It must still be able to write there once the release is locked, or the site can break.

- **With [itinerisltd.trellis_acorn_deploy](https://github.com/ItinerisLtd/trellis-acorn-deploy):** do not list any Acorn paths.
  That role moves Acorn's storage out of the web root and adds the new paths itself.
  See [how to use the two roles together](https://github.com/ItinerisLtd/trellis-acorn-deploy#use-with-trellis_read_only_releases).
- **Without it:** add Acorn's default storage directory before you enable the lock:

  ```yaml
  # group_vars/all/main.yml
  trellis_read_only_releases_writable_paths:
    - web/app/cache/acorn
  ```

  If you run `wp acorn optimize` in your own deploy hook, put that hook in `trellis_read_only_releases_lock_before`.

## Variables

Set these in `group_vars/all/main.yml` for every environment, or in `group_vars/<environment>/main.yml` for one, such as `group_vars/production/main.yml`.

| Variable | Default | Description |
| --- | --- | --- |
| `trellis_read_only_releases_enabled` | `false` | Whether to lock each release once it is deployed. |
| `trellis_read_only_releases_writable_paths` | `[]` | Directories or files PHP may write to, relative to the release. A missing one is created as a directory, so a file must already be in the release. Existing ones keep their permissions. |
| `trellis_read_only_releases_lock_before` | Trellis's `roles/deploy/hooks/finalize-after.yml` | Task files to run once the site has switched to the new release, before it is locked. They run even when the lock is disabled. |

Shared directories such as uploads are symlinks out of the release, so they stay writable and do not need listing.

If something needs another writable path, the PHP error log shows `Permission denied` or `failed to open stream`.
Keep writable paths outside the web root where you can.

Another role can add writable paths with `set_fact`, in any hook that runs before the lock:

```yaml
- name: Keep the example cache writable
  ansible.builtin.set_fact:
    trellis_read_only_releases_writable_paths: >-
      {{ trellis_read_only_releases_writable_paths | default([]) | union(['storage/example']) }}
```

Do not pass this variable with `--extra-vars`.
It overrides `set_fact`, so paths added by other roles would be ignored.

## Disabling the lock

Set `trellis_read_only_releases_enabled` to `false` and deploy.
The new release stays writable.

The unlock hooks still run while the lock is disabled, so Composer and pruning keep working with releases that earlier deploys locked.
The older releases Trellis keeps stay read-only until it prunes them.

Keep the hooks in place until no release left on the server is read-only.
When you remove them, move the entries in `trellis_read_only_releases_lock_before` back to `deploy_finalize_after`.

## Rolling back

Do not run `trellis rollback` with locked releases.
It either fails while pruning a locked release, which can leave that release partly deleted, or switches the release and then fails while marking the old one as unfinished.

Use one of these instead:

### Switch back to the previous release

This is the fastest way, while that release is still on the server.

1. Choose the release.
   Never use one that contains a `DEPLOY_UNFINISHED` file, because that is a failed, incomplete build.
2. Point `current` at it:

   ```bash
   ln -sfn /path/to/example.com/releases/<release> /path/to/example.com/current
   ```

3. In the `current` directory, check the `template_root` and `stylesheet_root` options in the WordPress database, which say where the active theme is:

   ```bash
   cd /path/to/example.com/current
   wp option get template_root
   wp option get stylesheet_root
   ```

   If WP-CLI says it could not get an option, that option is not set, so there is nothing to change.
   They can contain a full release path, for example when the active theme is a WordPress core theme, and Trellis updates that path on each deploy.
   If either one contains a release path, use `wp option update` to change it to the release you switched to.
   A wrong path can leave the site without a theme.

   On multisite, each site has its own copy of these options.
   List the sites with `wp site list --field=url`, then check and update both options for each one by adding `--url=<site URL>` to the commands.
4. Purge the site's caches.
5. Check that the release's `web/index.php` is read-only, and redeploy soon if it is not.
   The release may not be locked, for example if it was deployed before you enabled the lock.
   Trellis uses `web` as the site's public directory unless you set `public_path` for the site in `group_vars/<environment>/wordpress_sites.yml`.
   If you did, check `index.php` in that directory instead.

### Redeploy the previous git ref

Use this when the release you want to go back to is no longer on the server, because Trellis has pruned it.
Deploy the git commit or tag that release was built from.

### After rolling back

Neither way of rolling back reverts database changes.
The next deploy works as normal, and never prunes the release that is current when it starts.

## Limitations

Site Health shows two critical notices on a locked release.
Both are expected, because WordPress cannot update itself there:

- "The upgrade directory exists but is not writable"
- "Background updates are not working as expected"

## Testing

```bash
pip install -r tests/requirements.txt
ansible-playbook -i 'localhost,' -c local tests/test.yml
```

The tests run a small copy of the Trellis deploy steps in a temporary directory.
Run them as a normal user, because root ignores write permission.

## Author Information

[trellis-read-only-releases](https://github.com/ItinerisLtd/trellis-read-only-releases) is an [Itineris Limited](https://www.itineris.co.uk/) project created by [Lee Hanbury-Pickett](https://github.com/codepuncher).

Special thanks to [the Roots team](https://roots.io/about/) whose [Trellis](https://github.com/roots/trellis) makes this project possible.

## Feedback

Please submit an [issue](https://github.com/ItinerisLtd/trellis-read-only-releases/issues/new) with anything you do or do not like, or fork the project and make suggestions.

## License

[trellis-read-only-releases](https://github.com/ItinerisLtd/trellis-read-only-releases) is released under the [MIT License](https://opensource.org/licenses/MIT).
