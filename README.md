# Portfolio website (S3 + CloudFront + Route 53)

A one-page site that links to all my projects: **https://d1atll105ofo4c.cloudfront.net**

It's hosted the way most static sites on AWS are: a private S3 bucket with CloudFront in front of it for HTTPS and edge caching. It runs on the free CloudFront address for now, and the Route 53 and ACM steps for a custom domain are below.

This is the simpler sibling of my [Cloud Resume Challenge](https://github.com/ammtee/cloud-resume-challenge). No backend, no database, just the hosting part done properly.

## Setup

```
www.<my-domain>  ──Route 53 alias──>  CloudFront  ──OAC──>  S3 bucket (private)
                                      ACM cert (us-east-1)
                                      HTTP redirects to HTTPS
```

| Piece | Why |
|---|---|
| S3 bucket, all public access blocked | Nobody can read files straight from S3, only through CloudFront. |
| Origin Access Control | CloudFront signs its requests to S3. The bucket policy in `iam/bucket-policy.json` allows only my distribution's ARN. |
| ACM certificate in us-east-1 | CloudFront only uses certificates from that region. |
| Route 53 alias record | Alias records to CloudFront are free and work at the root of the domain, where a CNAME can't. |
| Custom error page | `404.html`, so a wrong link doesn't show an S3 XML error. |

## Quick build (no custom domain)

```bash
BUCKET=portfolio-<something-unique> bash scripts/create-site.sh
```

That creates the private bucket, the Origin Access Control and the distribution, applies the bucket policy and uploads the site. This is how the live version was built.

## Build steps with a custom domain

1. Create the bucket and leave "Block all public access" on.
2. Request the certificate in ACM (us-east-1) for `<domain>` and `www.<domain>`, validate with DNS in Route 53.
3. Create the CloudFront distribution with the bucket as origin and a new OAC. Set the default root object to `index.html`, redirect HTTP to HTTPS, add both domain names and the certificate.
4. Apply the bucket policy: `BUCKET=... DISTRIBUTION_ID=... bash scripts/render-policy.sh iam/bucket-policy.json > policy.json`, then `aws s3api put-bucket-policy --bucket <bucket> --policy file://policy.json`.
5. In Route 53, add A and AAAA alias records for both names pointing at the distribution.
6. Deploy: `BUCKET=... DISTRIBUTION_ID=... bash scripts/deploy.sh`

`iam/site-deployer-policy.json` is the only policy my deploy user needs: list and write one bucket, and clear one distribution's cache.

## Status

- [x] Site and scripts written
- [x] Bucket (private), Origin Access Control and CloudFront created, live on HTTPS (29 Dec 2026)
- [ ] Custom domain in Route 53

## Checks once it's live

```bash
curl -I http://www.<domain>        # should be 301 to https
curl -I https://www.<domain>       # 200, with an x-cache header from CloudFront
curl -I https://<bucket>.s3.amazonaws.com/index.html   # 403, the bucket isn't public
```
