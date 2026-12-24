# SharedContracts

Four independent Swift libraries for macOS 15 and iOS 18 or later. There
are no third-party dependencies. The package uses the [Apache-2.0 license](LICENSE).

Use Swift 6.4 or later. Add the repository in Swift Package Manager and
select the products you use. Run `swift test` from the package root to
check all four products offline. The example fixtures are synthetic.

For bug reports, open a GitHub issue with a minimal example. Keep account
data and credentials out of reports. See [SECURITY.md](SECURITY.md) for
security reports.

## Checking an address

Use `PublicAddress.isPublicName` to check a lookup name and
`PublicAddress.checkedAnswers` on the complete set of bare IP literals
returned by your resolver. An empty set or one rejected answer fails the
whole lookup. The result contains the checked addresses in network byte
order. Pin the connection to one of those addresses and verify TLS against
the original hostname. Repeat the checks on every attempt. The library
does no URL validation, resolution or networking.

## Reading event streams

Create a parser for each connection and pass it raw bytes. Both readers
handle LF, CRLF and CR across chunks. Only a blank line completes a data
event. Discard the parser on disconnect.

- `ServerSentEventParser.push` reports named events, comments and retry
  hints. By default it throws `TooLong` past 64 KiB per line or joined data
  payload. Close the stream on that error. Apply the client's reconnect
  policy to retry hints.
- `SSEStreamParser.feed` returns only the data strings for sync. It drops
  an oversized frame through its blank line and continues. Its defaults
  are 64 KiB per line and 1 MiB per joined payload.

Neither reader tracks event IDs. On reconnect, refresh from the last
successful sync or feed cursor.

## Making an OAuth proof

On Apple platforms, `try PKCE()` uses system randomness and CryptoKit to
prepare a verifier and S256 challenge for one authorization attempt. On
other platforms supply 32 fresh bytes from a cryptographic random source
and a trusted SHA-256 function to `PKCE(entropy:sha256:)`. Return the 32 raw
digest bytes. The package performs the unpadded base64url encoding.

Send only the challenge and method `S256` with the authorization request.
Keep the verifier private for the code exchange and discard it afterward.
The package performs no token exchange or storage.

## Reading a document

Choose a destination, a byte limit and an ordered list of secret names in
trusted code. Give `SettingsContract` a Codable wire type with only the
portable fields. Keep its encoding lossless. Explicit nulls must stay null.
Normalizing an ID or dropping a field before the round trip can make a valid
document fail the shape check.

Module IDs start with a lowercase ASCII letter and use up to 64 lowercase
ASCII letters, digits or hyphens. Top-level setting keys and secret names
start with an ASCII letter and use up to 64 ASCII letters, digits or
underscores. They must be unique across both lists when ignoring case.
The exact names of JavaScript Object prototype properties are reserved.

The reader checks the decoded JSON shape, including nested objects. It uses
Foundation's JSON parsing rules. The validation closure must enforce module
rules such as valid project IDs and filter limits. Convert the returned value
to a preview and check the account and revision again when the user applies
it. Reading a document never grants access or applies changes.

If this is useful to you, you can [buy us a coffee](https://buymeacoffee.com/bespokebits).
