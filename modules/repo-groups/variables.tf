variable "repositories" {
  description = "Own topics, optional group, and whether a group is required, of each repository, keyed by repository name."
  type = map(object({
    topics = optional(list(string), [])
    group  = optional(string)
    needed = optional(bool, false)
  }))
  nullable = false
}
