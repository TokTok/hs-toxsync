# Share conformance cases

The results every Tox.Share implementation must compute for group file
transfers. hs-toxsync is the reference. Write a case's inputs, then run:

```
BLESS=1 bazel run //hs-toxsync:testsuite -- --match /Tox.Share.Conformance/
prettier --write hs-toxsync/test/share/conformance/*.json
```

to fill in its results. Review them before committing.

Runners: `Tox.Share.ConformanceSpec` in hs-toxsync and `ShareConformanceTest`
in the `sync` library of jvm-toxcore-c (`tools/update-share-conformance` copies
the cases).

## Values

- Bytes and file IDs are lowercase hex. File kinds are numbers.
- Packets are `{"tag": fields}`. The tags are `request`, `init`, `init2`,
  `init_ack`, `data`, `data_ack`, `message`, `have`, `bitset`, `have_all` and
  `announce`, and the fields are those of `Tox.Share.Packet` in `snake_case`.

## Files

- `codec.json`: lists of `bytes`. Blessing adds the decoded value (`null` if
  rejected) and `round_trip`, true if encoding the value gives the same bytes
  back. The lists are:
  - `packets`: decoded as `packet` on `channel` (`public` or `private`).
  - `infos`: decoded as `info`, with `id` set to the SHA1 of the info.
  - `ranges` of history (HS2) requests, decoded as a `range`.
  - `logs`: decoded as `log`, skipping unreadable entries.

  The list `chunk_sizes` gives the chunk size for a file of each `size`
  instead.

- `transfers.json`: file transfers with one peer (see Transfers below).
- `swarm.json`: the SHA1 swarm (see Swarm below).

## Transfers

A case starts with no transfers. Our data packets carry at most 1369 bytes. A
step happens at `at` seconds and does one thing:

- `start` sending a file of this `kind`, `id` and `data`.
- `receive` a packet from the peer. With `seqs` (`[first, last]`), a `data`
  packet comes once for each sequence number from first to last.
- `accept` or `decline` an offered transfer.
- `tick`. Clients tick every few milliseconds.
- `leave`: peer leaves the group.

Steps with `out` check the outputs in order:

- `{"send": packet}`
- `{"offered": {"transfer", "kind", "id", "size"}}`
- `{"got": {"transfer", "offset", "data"}}`. Data passed on in pieces that
  follow each other is one piece.
- `{"received": {"transfer", "ok"}}` and `{"sent": {"transfer", "ok"}}` at the
  end of a transfer.

Tox.Share differs from NGCFT1 in these ways, so other NGCFT1 implementations
pass `codec.json` but not all of `transfers.json`:

- A receiving transfer buffers at most 1024 packets past a gap. Later packets
  remain unacked until the sender retransmits them.
- A receiving transfer gives up when the sender sends nothing for 30 seconds
  times the number of transfers running from that peer.

## Swarm

A case starts with an empty swarm, and peers have names. A step happens at
`at` seconds and does one thing:

- `download` a file `id` from `peer` or `learn` about it without downloading.
- `fetch` or `share` the file of an info, in hex.
- `pause` a file.
- `heard` a `packet` from a `peer`.
- `wants`: file and chunk requested by a REQUEST as `{"id", "chunk"}` (`chunk`
  is `null` for the info) or `null`.
- `offered`: a peer offers a transfer. The output says if we `take` it.
- `got` data from a transfer. `received` ends the transfer, `ok` or not.
- `tick`. `joined`: a peer joins the group.
- `leave`: a peer leaves.

Steps with `out` check the outputs in order: `{"send": {"peer", "packet"}}`,
`{"send_all": packet}`, `{"learned": {"id", "info"}}`,
`{"chunk": {"id", "index", "data"}}` and `{"finished": {"id"}}`.

Because the swarm picks peers and chunks at random, implementations may diverge.
These cases constrain the state to a single valid peer and chunk.
