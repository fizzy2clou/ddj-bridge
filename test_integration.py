import sys, types, unittest, time
sys.path.insert(0,'Resources')
sys.modules['hid']=types.ModuleType('hid'); sys.modules['rtmidi']=types.ModuleType('rtmidi')
import ddj_bridge_worker as w
w.emit=lambda *a,**k: None
class Integration(unittest.TestCase):
    def setUp(self): self.e=w.Engine(16)
    def midi(self,status,note,vel): self.e.midi_callback(([status,note,vel],0))
    def test_cues(self):
        for d in range(1,5):
            n=self.e.needles[d]; o=self.e.osc.decks[d]; main=0x90+d-1; pad=0x90+d+6
            for status,note in [(main,12)]+[(pad,i) for i in range(8)]:
                n.playing=False; o.angle=1234; self.midi(status,note,127); self.assertEqual(o.angle,0)
                o.angle=400; self.midi(status,note,0); self.assertEqual(o.angle,0)
                n.playing=False; self.midi(status,note,127); o.angle=500; self.midi(main,11,127); self.midi(status,note,0); self.assertEqual(o.angle,500)
    def test_playing_hotcue(self):
        self.e.needles[2].playing=True; self.midi(0x98,0,127); self.e.osc.decks[2].angle=600; self.midi(0x98,0,0); self.assertEqual(self.e.osc.decks[2].angle,600)
    def test_title_and_guard(self):
        o=self.e.osc.decks[2]; o.angle=100; self.e.reset_vinyl(2,'A'); self.assertEqual(o.angle,0); o.angle=300; self.e.reset_vinyl(2,'A'); self.assertEqual(o.angle,300)
        o.reset(1,.1); o.consume('playback/time',10,1.01); o.consume('playback/time',10.2,1.05); self.assertEqual(o.angle,0); o.consume('playback/time',10.22,1.12); self.assertAlmostEqual(o.angle,40)
    def test_display(self):
        o=self.e.osc.decks[2]; o.consume('song/duration',200,1); o.consume('playback/bpm',120,1); o.consume('playback/time',50,1)
        self.assertEqual(self.e.osc_display(2,(100,2,4,100),1.1),(120,2,50,200))
        self.e.mirror_remaining[2]=True; self.assertEqual(self.e.osc_display(2,(100,2,4,-1),1.1),(120,2,150,-1))
        self.e.mirror_remaining[2]=False; self.assertEqual(self.e.osc_display(2,(100,2,4,-1),1.1),(120,2,50,-1))
        self.assertEqual(self.e.osc_display(2,(100,2,4,100),4),(100,2,4,100))
    def test_display_reset(self):
        o=self.e.osc.decks[2]; o.consume('song/duration',200,1); o.consume('playback/bpm',120,1); o.consume('playback/time',50,1)
        o.reset(1.1,.1)
        self.assertEqual(self.e.osc_display(2,(0,2,0,0),1.15),(120,2,50,200))
        o.consume('playback/time',10,1.16)
        self.assertEqual(self.e.osc_display(2,(0,2,0,0),1.17),(120,2,10,200))
    def test_boundary(self):
        o=self.e.osc.decks[2]; o.consume('playback/time',0,1); o.consume('playback/time',0,1.04)
        o.boundary_jog(-100,1.05,True); self.assertEqual(o.angle,3500)
        o.boundary_jog(50,1.06,True); self.assertEqual(o.angle,3550)
        o.consume('playback/time',.01,1.07); self.assertEqual(o.angle,3550)
        o.consume('playback/time',.02,1.08); self.assertAlmostEqual(o.angle,3570)
    def test_negative(self):
        o=self.e.osc.decks[2]; o.consume('playback/time',0,1); o.consume('playback/time',-.1,1.1); self.assertAlmostEqual(o.angle,3400)
if __name__=='__main__':unittest.main()
