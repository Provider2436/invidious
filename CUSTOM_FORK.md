# Custom fork notes

This branch (`custom`) is upstream Invidious plus a few small changes.
Every change in existing files is marked with a `[custom fork]` comment, so
`git grep "custom fork"` lists them all.

## Features

Two per-user preferences (Preferences → Subscription preferences). They only
affect the subscription feed (web page, `/feed/private` RSS and
`/api/v1/auth/feed`):

- **Hide Shorts**: a video counts as a Short when the channel's RSS feed links
  it as `youtube.com/shorts/<id>`.
- **Hide members-only videos**: detected from the "Members only" badge on the
  channel's *Videos* tab.

The flags live in their own table, `channel_video_flags`. Invidious creates it
at startup, so no manual migration is needed. They're filled in as channels
are refreshed, so videos already in the database before the upgrade are only
flagged once their channel is refreshed again. Members-only live streams that
never show up on the Videos tab can't be detected.

## Files

| File | Change |
| --- | --- |
| `src/invidious/database/channel_video_flags.cr` | new: table + filter logic |
| `src/invidious/user/users.cr` | feed SQL queries use the filter |
| `src/invidious/channels/channels.cr` | record flags while refreshing channels |
| `src/invidious/routes/feeds.cr` | record Shorts flag from PubSub notifications |
| `src/invidious/yt_backend/extractors.cr` | keep the members-only badge |
| `src/invidious/helpers/serialized_yt_data.cr` | `VideoBadges::MembersOnly` |
| `src/invidious/config.cr`, `src/invidious/user/preferences.cr`, `src/invidious/routes/preferences.cr`, `src/invidious/views/user/preferences.ecr`, `locales/en-US.json` | the two preferences |
| `src/invidious.cr` | create the table at startup |
| `.github/workflows/custom-*.yml` | image build + upstream sync |

## Docker image

`.github/workflows/custom-build-image.yml` builds `ghcr.io/<owner>/invidious:latest`
(amd64 + arm64) on every push to `custom`. Use it in `docker-compose.yml`
instead of `quay.io/invidious/invidious:latest`.

## Upstream sync

`.github/workflows/custom-sync-upstream.yml` merges `iv-org/invidious` `master`
into `custom` every day. If the merge is clean it pushes, and that rebuilds the image.
If it conflicts, it opens an issue (and the run fails, which sends an
e-mail). To resolve a conflict by hand:

```sh
git remote add upstream https://github.com/iv-org/invidious.git  # once
git checkout custom && git pull
git fetch upstream && git merge upstream/master
# fix the conflicts, then
git commit && git push
```
