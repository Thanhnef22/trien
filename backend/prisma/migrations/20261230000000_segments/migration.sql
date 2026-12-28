CREATE TABLE "segments" (
    "id" UUID NOT NULL,
    -- Xóa tài khoản thì đoạn còn, tên người tạo mất.
    "created_by" UUID,
    "sport" "sport" NOT NULL,
    "name" TEXT NOT NULL,
    "length_m" DOUBLE PRECISION NOT NULL,
    -- [[vĩ độ, kinh độ, độ cao hoặc null], ...]
    "points" JSONB NOT NULL,
    "start_point" geography(Point, 4326) NOT NULL,
    "end_point" geography(Point, 4326) NOT NULL,
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "segments_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "segments_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "users"("id") ON DELETE SET NULL ON UPDATE CASCADE,
    CONSTRAINT "segments_length" CHECK ("length_m" BETWEEN 300 AND 20000)
);

CREATE INDEX "segments_start_point_idx" ON "segments" USING gist ("start_point");
CREATE INDEX "segments_created_by_idx" ON "segments"("created_by");

CREATE TABLE "segment_efforts" (
    "id" BIGSERIAL NOT NULL,
    "segment_id" UUID NOT NULL,
    "activity_id" UUID NOT NULL,
    "user_id" UUID NOT NULL,
    "started_at" TIMESTAMPTZ(3) NOT NULL,
    "finished_at" TIMESTAMPTZ(3) NOT NULL,
    "elapsed_s" INTEGER NOT NULL,

    CONSTRAINT "segment_efforts_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "segment_efforts_segment_id_fkey" FOREIGN KEY ("segment_id") REFERENCES "segments"("id") ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT "segment_efforts_activity_id_fkey" FOREIGN KEY ("activity_id") REFERENCES "activities"("id") ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT "segment_efforts_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT "segment_efforts_elapsed" CHECK ("elapsed_s" > 0)
);

CREATE UNIQUE INDEX "segment_efforts_segment_id_activity_id_started_at_key" ON "segment_efforts"("segment_id", "activity_id", "started_at");
CREATE INDEX "segment_efforts_segment_id_user_id_elapsed_s_finished_at_idx" ON "segment_efforts"("segment_id", "user_id", "elapsed_s", "finished_at");
CREATE INDEX "segment_efforts_activity_id_idx" ON "segment_efforts"("activity_id");
CREATE INDEX "segment_efforts_user_id_idx" ON "segment_efforts"("user_id");

-- Mỗi việc: so một buổi với mọi đoạn, hoặc một đoạn với mọi buổi.
CREATE TABLE "match_jobs" (
    "id" BIGSERIAL NOT NULL,
    "activity_id" UUID,
    "segment_id" UUID,
    "attempts" INTEGER NOT NULL DEFAULT 0,
    "run_after" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    -- Chỉ tên loại lỗi, không chứa dữ liệu người dùng.
    "last_error" TEXT,

    CONSTRAINT "match_jobs_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "match_jobs_activity_id_fkey" FOREIGN KEY ("activity_id") REFERENCES "activities"("id") ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT "match_jobs_segment_id_fkey" FOREIGN KEY ("segment_id") REFERENCES "segments"("id") ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT "match_jobs_one_target" CHECK (num_nonnulls("activity_id", "segment_id") = 1)
);

CREATE INDEX "match_jobs_run_after_idx" ON "match_jobs"("run_after");
CREATE INDEX "match_jobs_activity_id_idx" ON "match_jobs"("activity_id");
CREATE INDEX "match_jobs_segment_id_idx" ON "match_jobs"("segment_id");
