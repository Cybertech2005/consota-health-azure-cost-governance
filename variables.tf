variable "yourname" {
  description = "Your name, lowercase, no spaces. Used to make resource names unique."
  type        = string
}
 
variable "location" {
  description = "Azure region to deploy into."
  type        = string
  default     = "East US"
}
 
variable "alert_email" {
  description = "Email address to receive cost alert notifications."
  type        = string
}
 
variable "tags" {
  type = map(string)
  default = {
    organization        = "consota-health"
    department          = "it-infrastructure"
    environment         = "dev"
    data-classification = "non-phi"
    managed_by          = "terraform"
  }
}


