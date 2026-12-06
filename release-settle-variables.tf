variable "release_settle_wait_minutes" {
  description = "Minutes a release-please pull request's Merge Gate waits after the PR's last update (the release-settle environment's wait timer). Each rebuild restarts it, so a burst of merges ships as one release."
  type        = number
  default     = 5

  validation {
    condition     = var.release_settle_wait_minutes >= 1 && var.release_settle_wait_minutes <= 43200 && floor(var.release_settle_wait_minutes) == var.release_settle_wait_minutes
    error_message = "release_settle_wait_minutes must be a whole number from 1 to 43200 (GitHub's wait timer range)."
  }
}
