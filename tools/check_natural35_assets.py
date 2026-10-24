"""Verify note/ROM data and the actual packaged phone assets."""
from pathlib import Path
import zipfile,hashlib,json,math,sys
ROOT=Path(__file__).resolve().parents[1]
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
    notes=[int(x,16) for x in (ROOT/'rom/natural35_fcw.hex').read_text().split()]
    old=[int(x,16) for x in (ROOT/'rom/notes.hex').read_text().split()]
    assert len(notes)==35 and all(a<b for a,b in zip(notes,notes[1:]))
    for n in range(7,28):assert notes[n]==old[(n//7-1)*7+[4,5,6,0,1,2,3][n%7]]
    # Original FCWs were individually rounded; octave ratios are compared in
    # cents instead of assuming every historical integer is an exact double.
    octave_error=max(abs(1200*math.log2(notes[n+7]/(2*notes[n]))) for n in range(28))
    assert octave_error<0.001
    original=[int(x,16) for x in (ROOT/'rom/timbres4.hex').read_text().split()]
    compact=[int(x,16) for x in (ROOT/'rom/natural35_waves.hex').read_text().split()]
    body=[int(x,16) for x in (ROOT/'rom/natural35_body.hex').read_text().split()]
    assert body==[w>>16 for w in compact]
    for x in range(-32768,32768):assert (x*65535+32768-(1 if x<0 else 0))>>16==x
    for n in range(35):
        words=[int(x,16) for x in (ROOT/f'rom/natural35_piano_{n//4:02}.hex').read_text().split()][(n%4)*16:(n%4+1)*16]
        reference=(ROOT/f'rom/piano_{7*min(2,max(0,n//7-1))+[4,5,6,0,1,2,3][n%7]:02}.hex').read_text().split()
        if 7<=n<28:assert words==[int(x,16) for x in reference]
        for w in words:
            if w&((1<<48)-1):assert notes[n]*((w>>80)&0xffffff)<1<<47
    for bank in range(2):
        for phase in range(1024):
            index=(-phase)&511 if phase&512 else phase&511
            value=compact[bank*512+index]
            if phase&512:value=((-(value&65535))&65535)|(((-(value>>16))&65535)<<16)
            assert value==original[bank*1024+phase],(bank,phase)
    v23='--v23' in sys.argv
    apk=ROOT/('android/dist/natural35-v23-debug.apk' if v23 else 'android/dist/natural35-v21-debug.apk')
    with zipfile.ZipFile(apk) as z:
        assert z.read('assets/matrix32.html')==(ROOT/'web/natural35.html').read_bytes()
        assert z.read('assets/natural35.js')==(ROOT/'web/natural35.js').read_bytes()
        assert b'natural35.js' in z.read('assets/matrix32.html')
    tracked=[ROOT/'web/natural35.html',ROOT/'web/natural35.js',apk,*((ROOT/'rom').glob('natural35*.hex')),ROOT/'rom/notes.hex',ROOT/'rom/timbres4.hex']
    if v23:
        tracked += [ROOT/'scores/normal_no_more_original.mid',ROOT/'scores/normal_no_more_full.json',ROOT/'rom/song_normal_full.hex']
        score=json.loads((ROOT/'scores/normal_no_more_full.json').read_text())
        assert score['events']==1223 and score['dropped']==score['folded']==0
        assert score['source_sha256']==sha(ROOT/'scores/normal_no_more_original.mid')
        from midi_to_song import parse_midi,tick_to_ms
        division,tempos,original_notes=parse_midi(ROOT/'scores/normal_no_more_original.mid')
        expected=sorted((round(tick_to_ms(division,tempos,a)),n,v,round(tick_to_ms(division,tempos,b))) for a,n,v,b in original_notes)
        actual=sorted((n['start_ms'],n['note'],n['velocity'],n['start_ms']+n['duration_ms']) for n in score['notes'])
        assert actual==expected
        midi=[36+12*(n//7)+[0,2,4,5,7,9,11][n%7] for n in range(35)]+[35,54,66]
        assert all(midi[n['voice']]==n['note'] for n in score['notes'])
        words=[int(x,16) for x in (ROOT/'rom/song_normal_full.hex').read_text().split()][:score['gate_events']]
        ons=[(w>>44,(w>>38)&63) for w in words if ((w>>38)&63)<38]
        assert sorted(ons)==sorted((n['start_ms'],n['voice']) for n in score['notes'])
        states={w>>44:w&((1<<38)-1) for w in words}
        for at,mask in states.items():
            expected_mask=sum(1<<v for v in {n['voice'] for n in score['notes'] if n['start_ms']<=at<n['start_ms']+n['duration_ms']})
            assert mask==expected_mask
    result=dict(passed=True,hardware_tested=False,notes=35,exact_inner_notes=21,octave_error_cents=octave_error,exact_wave_samples=2048,apk_sha256=sha(apk),inputs={p.relative_to(ROOT).as_posix():sha(p) for p in tracked})
    (ROOT/('sim_out/natural35-v23/assets-result.json' if v23 else 'sim_out/natural35-v22/assets-result.json')).write_text(json.dumps(result,indent=2))
    print(json.dumps(result))
if __name__=='__main__':main()
