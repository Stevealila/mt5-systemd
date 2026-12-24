"""Wire protocol shared by the bridge server and its Linux client.

Frame: [4-byte length][JSON header][4-byte length][raw blob]. Standard library only.
"""
import json
import socket
import struct

_LEN = struct.Struct(">I")
MAX_HEADER = 16 * 1024 * 1024
MAX_BLOB = 512 * 1024 * 1024


def _recv_exactly(sock: socket.socket, n: int) -> bytes:
    buf = bytearray(n)
    view = memoryview(buf)
    got = 0
    while got < n:
        chunk = sock.recv_into(view[got:], n - got)
        if not chunk:
            raise ConnectionError("socket closed mid-message")
        got += chunk
    return bytes(buf)


def _recv_block(sock: socket.socket, limit: int) -> bytes:
    size = _LEN.unpack(_recv_exactly(sock, 4))[0]
    if size > limit:
        raise ConnectionError(f"frame too large: {size} bytes")
    return _recv_exactly(sock, size)


def send_msg(sock: socket.socket, header: dict, blob: bytes = b"") -> None:
    """Send one header dict plus an optional raw binary blob."""
    hbytes = json.dumps(header).encode("utf-8")
    sock.sendall(_LEN.pack(len(hbytes)))
    sock.sendall(hbytes)
    sock.sendall(_LEN.pack(len(blob)))
    if blob:
        sock.sendall(blob)


def recv_msg(sock: socket.socket):
    """Return (header, blob). Raises ConnectionError on close or oversize."""
    header = json.loads(_recv_block(sock, MAX_HEADER).decode("utf-8"))
    return header, _recv_block(sock, MAX_BLOB)
