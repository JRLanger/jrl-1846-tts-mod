"""Runs Lua in a running Tabletop Simulator and prints the result.

Usage: python3 tools/tts_run.py <guid or -1 for Global> <file.lua>

Uses TTS's external editor API: it sends the script to 127.0.0.1:39999 and
listens on 39998 for the answer. TTS must be open with a game loaded.
The script runs as a new chunk: it cannot see the target script's `local`
functions or variables, only its globals. `return` a value to see it here.
"""
import json
import socket
import sys
import threading

guid = sys.argv[1]
script = open(sys.argv[2]).read()
result = {}

server = socket.socket()
server.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
server.bind(('127.0.0.1', 39998))
server.listen(5)
server.settimeout(10)


def listen():
    try:
        while True:
            connection, _ = server.accept()
            data = b''
            while True:
                chunk = connection.recv(65536)
                if not chunk:
                    break
                data += chunk
            connection.close()
            try:
                message = json.loads(data.decode())
            except ValueError:
                continue
            if message.get('messageID') == 5:      # return value
                result['value'] = message.get('returnValue')
                return
            if message.get('messageID') == 3:      # error
                result['error'] = message.get('error')
    except socket.timeout:
        pass


thread = threading.Thread(target=listen)
thread.start()
sender = socket.create_connection(('127.0.0.1', 39999))
# returnID is required, or TTS sends nothing back
sender.sendall(json.dumps({'messageID': 3, 'returnID': 5, 'guid': guid, 'script': script}).encode())
sender.close()
thread.join()
print(result.get('error') or result.get('value'))
