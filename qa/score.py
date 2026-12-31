"""Synthesize the island score, foamy surf, birds and action sounds. No sample assets."""
from pathlib import Path
import numpy as np
from scipy import signal
from scipy.io.wavfile import write
root=Path(__file__).resolve().parents[1]/'game'/'audio'
root.mkdir(exist_ok=True)
S=24000
rng=np.random.default_rng(345)
def noise(t,low,high):
    a=signal.sosfilt(signal.butter(2,[low,high],'bandpass',fs=S,output='sos'),rng.normal(size=len(t)))
    return a/(np.std(a)+1e-8)
def store(name,a):
    write(root/(name+'.wav'),S,(np.tanh(a)*30000).astype(np.int16))
def time(n):return np.arange(int(S*n))/S
t=time(96)
out=np.zeros((len(t),2))
for ear in range(2):
    out[:,ear]=(.018*noise(t,90,580)+.006*noise(t,800,2700))*(.78+.23*np.cos(t*np.pi/4+ear*.6+np.sin(t*2*np.pi/12)))
def mix(start,y,pan):
    ix=(int(start*S)+np.arange(len(y)))%len(t)
    out[ix,0]+=y*np.sqrt(1-pan)
    out[ix,1]+=y*np.sqrt(pan)
def chime(note,d=4):
    u=time(d)
    f=440*2**((note-69)/12)
    v=np.pi*2*f*u
    return (np.sin(v)+.42*np.sin(v*2.003)*np.exp(-u*2)+.22*np.sin(v*3.04)*np.exp(-u*5)+.21*np.sin(v*.999))*np.exp(-u*6/d)*(1-np.exp(-u*160))*np.minimum((d-u)*10,1)
for bar,chord in enumerate([[50,57,64,66,69],[45,52,59,64,69],[47,54,61,62,66],[43,50,57,59,62],[50,57,61,64,66],[42,49,57,61,64],[43,50,57,62,66],[45,52,59,62,64]]*2):
    for j,part in enumerate([0,1,3,2,4,3,1,2]):
        if j>1 and rng.random()<.42:continue
        k=bar*6+j*.625
        v=chime(chord[part]+(12 if bar>=8 and j>2 else 0),5.7 if j<2 else 3.8)*(.105 if j==0 else .063)*rng.uniform(.7,1.)
        pan=.25+.11*part
        mix(k,v,pan)
        mix(k+.34,v*.23,1-pan)
        mix(k+.76,v*.13,pan)
    for pitch in chord[1:4]:
        u=time(8)
        mix(6*bar-.75,.012*np.sin(2*np.pi*440*2**((pitch-69)/12)*u+np.sin(u*3)*.18)*np.sin(u*np.pi/8)**2,rng.uniform(.2,.8))
for start in [4,17,41,65,82]:
    for n in range(3):
        u=time(.24)
        mix(start+n*.31,.023*np.sin(2*np.pi*((1900+210*n)*u+180*np.sin(11*u)*u))*np.sin(u*np.pi/.24)**3,.24+.12*n)
store('isles',out)
for name,seq in dict(click=[81],lift=[64,71],dip=[69,62],leaf=[71,76,78],settle=[62,66,69],save=[69,73,76]).items():
    a=np.zeros(S)
    for j,p in enumerate(seq):
        y=chime(p,.26 if name=='click' else .53)*.21
        a[int(j*S*.062):int(j*S*.062)+len(y)]+=y
    store(name,a)
u=time(2.5)
store('rain',.12*noise(u,340,7800)*np.sin(u*np.pi/2.5)**1.3)
store('bolt',(.4*noise(u,44,180)*np.exp(-u*2)+.38*noise(u,200,5100)*np.exp(-u*20))*(1+.22*np.cos(u*48)))
