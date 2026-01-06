# 1) Install Anaconda (once)
choco install -y anaconda3

# 2) Create env (once)
conda create -n FramePack python=3.10 -y

# 3) Activate env (each new shell)
conda activate FramePack

# 4) Get FramePack (once)
mkdir framepack -ErrorAction SilentlyContinue
cd framepack
git clone https://github.com/lllyasviel/FramePack.git
cd FramePack

# 5) Install deps (once / when updating)
pip install torch torchvision torchaudio --index-url https://download.pytorch.org/whl/cu126
pip install -r requirements.txt

# 6) Run locally (recommended)
python demo_gradio.py --server 127.0.0.1 --inbrowser
