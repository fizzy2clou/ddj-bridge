import sys,struct,socket,unittest
sys.path.insert(0,'Resources')
from osc_needle import Deck, Receiver, messages

def string(s):
    b=s.encode()+b'\0';return b+b'\0'*((-len(b))%4)
def msg(deck,pos):return string(f'/djay/turntable{deck}/playback/time')+string(',d')+struct.pack('>d',pos)
class Tests(unittest.TestCase):
    def test_motion(self):
        d=Deck();d.consume('playback/time',10,1);d.consume('playback/time',10.1,1.1);self.assertAlmostEqual(d.angle,200);d.consume('playback/time',10.05,1.2);self.assertAlmostEqual(d.angle,100);d.consume('playback/time',20,1.3);self.assertAlmostEqual(d.angle,100);d.consume('playback/time',20.1,2);self.assertAlmostEqual(d.angle,100);self.assertEqual(d.status(3),'stale');d.consume('song/title','new',3);self.assertEqual(d.angle,0)
    def test_loop(self):
        d=Deck();d.loop=True;d.loop_in=10;d.loop_out=12;d.consume('playback/time',11.99,1);d.consume('playback/time',10.01,1.02);self.assertAlmostEqual(d.angle,40)
    def test_udp(self):
        r=Receiver();r.open();s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM)
        try:
            a=msg(4,3);b=msg(4,3.02);bundle=b'#bundle\0'+bytes(8)+struct.pack('>i',len(a))+a+struct.pack('>i',len(b))+b
            s.sendto(bundle,('127.0.0.1',10000));r.drain();self.assertAlmostEqual(r.decks[4].angle,40);self.assertEqual(r.decks[1].angle,0)
        finally:s.close();r.close()
if __name__=='__main__':unittest.main()
