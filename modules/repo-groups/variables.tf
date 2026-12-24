variable "repositories" {
  description = "Own topics and optional group of each repository, keyed by repository name."
  type = map(object({
    topics = optional(list(string), [])
    group  = optional(string)
  }))
  nullable = false
}
