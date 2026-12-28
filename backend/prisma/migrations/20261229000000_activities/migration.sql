CREATE TYPE "sport" AS ENUM ('run', 'ride', 'hike');

CREATE TABLE "activities" (
    "id" UUID NOT NULL,
    "user_id" UUID NOT NULL,
    "sport" "sport" NOT NULL,
    "name" TEXT NOT NULL,
    "started_at" TIMESTAMPTZ(3) NOT NULL,
    "ended_at" TIMESTAMPTZ(3) NOT NULL,
    "distance_m" DOUBLE PRECISION NOT NULL,
    "ascent_m" DOUBLE PRECISION NOT NULL,
    "moving_ms" INTEGER NOT NULL,
    "imported" BOOLEAN NOT NULL,
    "ranked" BOOLEAN NOT NULL DEFAULT false,
    "revision" BIGINT NOT NULL,
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(3) NOT NULL,
    "deleted_at" TIMESTAMPTZ(3),

    CONSTRAINT "activities_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "activities_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE,
    -- Buổi nhập từ GPX không bao giờ được xếp hạng.
    CONSTRAINT "activities_imported_not_ranked" CHECK (NOT ("imported" AND "ranked"))
);

CREATE INDEX "activities_user_id_revision_idx" ON "activities"("user_id", "revision");

CREATE TABLE "activity_tracks" (
    "activity_id" UUID NOT NULL,
    -- JSON gốc đã nén gzip.
    "data" BYTEA NOT NULL,
    -- Đã cắt vùng riêng tư; trống nếu không còn gì.
    "open_path" geography(MultiLineString, 4326),

    CONSTRAINT "activity_tracks_pkey" PRIMARY KEY ("activity_id"),
    CONSTRAINT "activity_tracks_activity_id_fkey" FOREIGN KEY ("activity_id") REFERENCES "activities"("id") ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE INDEX "activity_tracks_open_path_idx" ON "activity_tracks" USING gist ("open_path");
