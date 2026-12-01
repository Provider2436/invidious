# [custom fork] Per-video flags (Shorts / members-only) used to filter the
# subscription feed.
#
# This is kept in its own table, instead of adding columns to `channel_videos`,
# so that upstream changes to that table (and to the per-user materialized
# views built from `channel_videos.*`) never conflict with this fork.
module Invidious::Database::ChannelVideoFlags
  extend self

  @@ready = false

  # Creates the table if needed. Called once at startup.
  def ensure_table
    PG_DB.exec <<-SQL
      CREATE TABLE IF NOT EXISTS public.channel_video_flags
      (
        id text NOT NULL PRIMARY KEY,
        is_short boolean NOT NULL DEFAULT false,
        members_only boolean NOT NULL DEFAULT false
      )
      SQL
    @@ready = true
  rescue ex
    LOGGER.error("ChannelVideoFlags: unable to create table 'channel_video_flags' " \
                 "(#{ex.message}). Hiding Shorts / members-only videos is disabled.")
  end

  def ready? : Bool
    @@ready
  end

  # Inserts or updates the flags of a video.
  # A `nil` value means "unknown": the stored value is kept (or `false` on insert).
  def upsert(id : String, is_short : Bool?, members_only : Bool?)
    return if !@@ready
    return if is_short.nil? && members_only.nil?

    request = <<-SQL
      INSERT INTO channel_video_flags (id, is_short, members_only)
      VALUES ($1, COALESCE($2::boolean, false), COALESCE($3::boolean, false))
      ON CONFLICT (id) DO UPDATE
      SET is_short = COALESCE($2::boolean, channel_video_flags.is_short),
          members_only = COALESCE($3::boolean, channel_video_flags.members_only)
      SQL

    PG_DB.exec(request, id, is_short, members_only)
  rescue ex
    LOGGER.warn("ChannelVideoFlags: unable to store flags for video #{id}: #{ex.message}")
  end

  # Returns the SQL condition (to be AND-ed) excluding the videos hidden by
  # the user's preferences, or `nil` when nothing has to be filtered.
  # `table` is the name of the table/view being queried (must be trusted).
  def feed_filter_condition(preferences : Preferences, table : String) : String?
    return nil if !@@ready

    flags = [] of String
    flags << "f.is_short" if preferences.hide_shorts
    flags << "f.members_only" if preferences.hide_members_only
    return nil if flags.empty?

    "NOT EXISTS (SELECT 1 FROM channel_video_flags f WHERE f.id = #{table}.id AND (#{flags.join(" OR ")}))"
  end

  # Same filtering as `feed_filter_condition`, for an already loaded list of videos.
  def filter(videos : Array(ChannelVideo), preferences : Preferences) : Array(ChannelVideo)
    return videos if videos.empty?
    return videos if !@@ready
    return videos if !preferences.hide_shorts && !preferences.hide_members_only

    request = <<-SQL
      SELECT id FROM channel_video_flags
      WHERE id = ANY($1)
        AND ((is_short AND $2::boolean) OR (members_only AND $3::boolean))
      SQL

    hidden = PG_DB.query_all(request, videos.map(&.id),
      preferences.hide_shorts, preferences.hide_members_only, as: String).to_set

    videos.reject { |v| hidden.includes?(v.id) }
  end
end
