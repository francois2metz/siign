# Siign

Integrate [Tiime][] with [e-signature][] to sign quotes.

Features:

- list Tiime quotes
- create Docage transaction from Tiime quotes
- Provide a simple interface for customers to sign quotes
- Update quote status to Tiime
- Receive notification once the quote change

## Configuration

You should the following environment variables:

```
# Tiime user email
TIIME_USER=
# Tiime password
TIIME_PASSWORD=
# e-signature user id
E_SIGNATURE_USER_ID=
# e-signature API key
E_SIGNATURE_API_KEY=
# The path to the sqlite database
DB_PATH=
# The webhook secret to protect the endpoint
WEBHOOK_SECRET=myimportantsecrettonotallowh4ck3rtosendnotification
# The notification URL when the quote is signed, refused, expired or aborted ${msg} will be replaced by the corresponding message
NOTIFICATION_URL=https://xxx.com?msg=${msg}
```

## Usage

    bundle exec puma

## Tests

    bundle exec rspec

## License

AGPL v3

[tiime]: https://www.tiime.fr/
[e-signature]: https://www.e-signature.eu/
