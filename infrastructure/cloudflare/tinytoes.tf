# Tiny Toes & Tots daycare site. Wrangler in the tinytoes repo owns the apex
# record (a Worker custom domain), so don't add one here.

resource "cloudflare_zone" "tinytoes" {
  account = {
    id = data.cloudflare_zone.jacobdrury.account.id
  }
  name = "tinytoesandtots.com"
  type = "full"
}

# Google Workspace mail. Copied from the Squarespace zone, which must stay
# untouched until mail is confirmed working here.
locals {
  tinytoes_mx = {
    "aspmx.l.google.com"      = 1
    "alt1.aspmx.l.google.com" = 5
    "alt2.aspmx.l.google.com" = 5
    "alt3.aspmx.l.google.com" = 10
    "alt4.aspmx.l.google.com" = 10
  }

  # DNS strings max out at 255 characters, so the DKIM key is split.
  tinytoes_txt = {
    "@"                 = "\"v=spf1 include:_spf.google.com ~all\""
    "google._domainkey" = "\"v=DKIM1; k=rsa; p=MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAh1IYTqeqv3kA/FIB41vOjBZbheyV8ZRT6piCMk8c8LzndGr0iAsBnxpRUT5Nd5ZGXThN1wNXLIio9QIPkDHQAg7g1AwE4vCZaNn14vLBGolXu6948OAheBycGLSMTN/phUKw1gOu5V6\" \"dVqMd3v8T+ZBxc63lbAahyrLvPgt2D+98eGncKPcxDEwMwwbY+1PtB2UKSjHd7Kc9mb67fNutzYsv2oo8ihO1xvWyEWyXWr+rvq5gw378UUYFIJf3lcu0NtmVMUyU8DN4yckXpu133UkH6wECISfe54w/jrd4LFi7tEGbnk+SYUu9jniydCjNClyYMxvY21HrfFAf8GJn\" \"JQIDAQAB\""
  }
}

resource "cloudflare_dns_record" "tinytoes_mx" {
  for_each = local.tinytoes_mx

  zone_id  = cloudflare_zone.tinytoes.id
  name     = cloudflare_zone.tinytoes.name
  type     = "MX"
  content  = each.key
  priority = each.value
  ttl      = 1
  comment  = "Google Workspace mail — managed by OpenTofu"
}

resource "cloudflare_dns_record" "tinytoes_txt" {
  for_each = local.tinytoes_txt

  zone_id = cloudflare_zone.tinytoes.id
  name    = each.key == "@" ? cloudflare_zone.tinytoes.name : "${each.key}.${cloudflare_zone.tinytoes.name}"
  type    = "TXT"
  content = each.value
  ttl     = 1
  comment = "Google Workspace mail — managed by OpenTofu"
}

# www has no server. The proxied placeholder lets the redirect rule answer.
resource "cloudflare_dns_record" "tinytoes_www" {
  zone_id = cloudflare_zone.tinytoes.id
  name    = "www.${cloudflare_zone.tinytoes.name}"
  type    = "AAAA"
  content = "100::"
  proxied = true
  ttl     = 1
  comment = "Redirects to the apex — managed by OpenTofu"
}

resource "cloudflare_ruleset" "tinytoes_redirects" {
  zone_id = cloudflare_zone.tinytoes.id
  name    = "Redirects"
  kind    = "zone"
  phase   = "http_request_dynamic_redirect"

  rules = [{
    ref         = "www_to_apex"
    description = "Send www to the apex"
    expression  = "(http.host eq \"www.${cloudflare_zone.tinytoes.name}\")"
    action      = "redirect"
    action_parameters = {
      from_value = {
        status_code           = 301
        preserve_query_string = true
        target_url = {
          expression = "concat(\"https://${cloudflare_zone.tinytoes.name}\", http.request.uri.path)"
        }
      }
    }
  }]
}

output "tinytoes_name_servers" {
  description = "Set these at the tinytoesandtots.com registrar (Squarespace)"
  value       = cloudflare_zone.tinytoes.name_servers
}
