import socket
import sys
import struct
import threading
import subprocess
import json
import os

# --- CONFIG ---
# Abstract sockets MUST start with a null byte in Python
SOCK_MAIN = '\0lisp-main'
SOCK_EVENT = '\0lisp-events'

def setup_socket(name):
    """Creates a listening abstract socket."""
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    try:
        s.bind(name)
    except OSError:
        # If a stale file exists, clear it
        if name[0] != '\0':
            try:
                os.remove(name)
            except:
                pass
            s.bind(name)
    s.listen(1)
    return s

def read_exact(sock, n):
    """Reads exactly n bytes from the socket."""
    data = b''
    while len(data) < n:
        packet = sock.recv(n - len(data))
        if not packet: return None
        data += packet
    return data

def socket_to_stdout(sock, tag):
    """Reads binary packets from Android, prints JSON lines to Lisp."""
    while True:
        try:
            # 1. Read 4-byte length header (Big Endian)
            header = read_exact(sock, 4)
            if not header: break
            length = struct.unpack('>I', header)[0]
            
            # 2. Read JSON body
            body = read_exact(sock, length)
            if not body: break
            
            # 3. Print to Lisp (as a single line with a source tag)
            msg = body.decode('utf-8')
            # We wrap it so Lisp knows which socket sent it
            output = json.dumps({"source": tag, "data": json.loads(msg)})
            print(output, flush=True)
        except Exception as e:
            break

def main():
    # 1. Setup BOTH Sockets (Fixes the BrokenPipe error)
    srv_main = setup_socket(SOCK_MAIN)
    srv_event = setup_socket(SOCK_EVENT)

    # 2. Wake Android
    # We pass the names WITHOUT the null byte to the AM command
    subprocess.run([
        "am", "broadcast", "--user", "0", 
        "-n", "com.termux.gui/.GUIReceiver",
        "--es", "mainSocket", "lisp-main",
        "--es", "eventSocket", "lisp-events"
    ], stdout=subprocess.DEVNULL)

    # 3. Accept Connections
    conn_main, _ = srv_main.accept()
    conn_event, _ = srv_event.accept()

    # 4. Handshake (JSON Protocol = 1)
    # Android sends nothing, we send 1 byte (value 1)
    conn_main.send(b'\1')
    # Android replies with 1 byte (value 0 for success)
    response = conn_main.recv(1)
    
    # 5. Start Listener Threads (Android -> Lisp)
    threading.Thread(target=socket_to_stdout, args=(conn_main, "main"), daemon=True).start()
    threading.Thread(target=socket_to_stdout, args=(conn_event, "event"), daemon=True).start()

    # 6. Main Loop (Lisp -> Android)
    # Read lines from Lisp Standard Input
    for line in sys.stdin:
        try:
            # Lisp sends pure JSON. We assume it's for the MAIN socket.
            payload = line.encode('utf-8')
            # Prepend the 4-byte length header
            header = struct.pack('>I', len(payload))
            conn_main.send(header + payload)
        except Exception as e:
            break

if __name__ == '__main__':
    main()
