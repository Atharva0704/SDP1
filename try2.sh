#!/bin/bash
set -e

echo "=========================================="
echo "   ORANSlice Installation Script (Ubuntu)  "
echo "=========================================="

# Step 1: Update system
echo "[1/9] Updating system..."
sudo apt-get update -y && sudo apt-get upgrade -y

# Step 2: Install dependencies
echo "[2/9] Installing dependencies..."
sudo apt-get install -y git build-essential cmake cmake-curses-gui \
    autoconf libtool pkg-config libboost-all-dev ninja-build \
    protobuf-compiler libprotoc-dev libssl-dev \
    python3 python3-pip python3-dev python3-venv \
    docker.io docker-compose

# Step 3: Clone ORANSlice repository
echo "[3/9] Cloning ORANSlice repository..."
if [ ! -d "$HOME/ORANSlice" ]; then
    git clone https://github.com/wineslab/ORANSlice.git $HOME/ORANSlice
    cd $HOME/ORANSlice/oai_ran/cmake_targets
    ./build_oai -I
    ./build_oai -w USRP --ninja --gNB

fi

# Step 4: Install protobuf-c
echo "[4/9] Installing protobuf-c..."
if [ ! -d "$HOME/protobuf-c" ]; then
    git clone https://github.com/protobuf-c/protobuf-c $HOME/protobuf-c
    cd $HOME/protobuf-c
    ./autogen.sh
    ./configure
    make -j$(nproc)
    sudo make install
    sudo ldconfig
fi

# Step 5: Build OAI gNB (with ORANSlice modifications)
echo "[5/9] Building OAI gNB..."
cd $HOME/ORANSlice/oai_ran/cmake_targets
./build_oai -I
./build_oai -w USRP --ninja --gNB

# Step 6: Setup Core Network (CN)
echo "[6/9] Setting up OAI Core Network..."
cd $HOME/ORANSlice/oai_cn/oai-cn5g-legacy
./restart_cn.sh || echo "⚠️ Core network restart script may need manual config."

# Step 7: Setup E2Sim
echo "[7/9] Setting up E2 Simulator..."
cd $HOME/ORANSlice/o-ran-e2sim
chmod +x run_e2sim.sh

# Step 8: Setup xApp Components
echo "[8/9] Preparing xApps..."
cd $HOME/ORANSlice/xapp_bs_connector
chmod +x run_xapp.sh

# Step 9: Final message
echo "[9/9] Installation complete!"
echo "You can now manually start the components as follows:"
echo "-----------------------------------------------------"
echo "Core Network:     cd ~/ORANSlice/oai_cn/oai-cn5g-legacy && ./restart_cn.sh"
echo "gNB (sim):        cd ~/ORANSlice/oai_ran/cmake_targets/ran_build/build && sudo ./nr-softmodem -O ../../../targets/PROJECTS/GENERIC-NR-5GC/CONF/ORANSlice.gnb.sa.band78.fr1.106PRB.usrpx310.conf --sa --rfsim"
echo "UE (sim):         cd ~/ORANSlice/oai_ran/cmake_targets/ran_build/build && sudo ./nr-uesoftmodem -O ../../../targets/PROJECTS/GENERIC-NR-5GC/CONF/nrUE_slice1.conf --sa --rfsim"
echo "E2Sim:            cd ~/ORANSlice/o-ran-e2sim && ./run_e2sim.sh <e2term-address> <e2term-port>"
echo "xApp Connector:   cd ~/ORANSlice/xapp_bs_connector && ./run_xapp.sh"
echo "xApp Controller:  cd ~/ORANSlice/base-xapp && python3 slicing_ctrl_influxdb_xapp_kpm.py"
echo "-----------------------------------------------------"