import ssl, time, os
from aiosmtpd.controller import Controller
from aiosmtpd.smtp import AuthResult
os.makedirs("/tmp/mails",exist_ok=True)
class Hd:
    async def handle_DATA(self, server, session, env):
        open(f"/tmp/mails/{time.time_ns()}.eml","wb").write(env.content); return "250 OK"
def auth(server, session, envelope, mechanism, data):
    ok = data.login==b"user@example.com" and data.password==b"abcdefghijklmnop"
    return AuthResult(success=ok)
ctx=ssl.create_default_context(ssl.Purpose.CLIENT_AUTH); ctx.load_cert_chain("/tmp/c.pem","/tmp/k.pem")
c=Controller(Hd(),hostname="127.0.0.1",port=8465,ssl_context=ctx,authenticator=auth,auth_require_tls=False)
c.start(); print("smtp up"); 
while True: time.sleep(3600)
