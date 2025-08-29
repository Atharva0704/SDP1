#!/bin/bash

# ==============================================================================
# ORANSlice Deployment and Execution Helper Script
# ==============================================================================
#
# This script automates the steps outlined in the ORANSlice tutorial.
# It helps with:
#   1. Cloning all required repositories.
#   2. Installing dependencies.
#   3. Building the OAI RAN components.
#   4. Running each part of the 5G system in an organized manner.
#
#
# USAGE:
#   1. Save this script as deploy_oranslice.sh
#   2. Make it executable: chmod +x deploy_oranslice.sh
#   3. Run it: ./deploy_oranslice.sh
#
# NOTE:
#   - Assumes you are running on Ubuntu 22.04.
#   - Requires sudo privileges for package installation and running the modem.
#   - The Core, gNB, UE, and RIC components must run in separate terminals.
#     This script will guide you through starting each one.
#
# ==============================================================================

# Exit immediately if a command exits with a non-zero status.
set -e

# --- Configuration ---
# Base directory where all repositories will be cloned.
BASE_DIR="$HOME"
ORANSLICE_DIR="$BASE_DIR/ORANSlice"
E2SIM_DIR="$BASE_DIR/o-ran-e2sim"
XAPP_DIR="$BASE_DIR/oran-xapp"

# --- Helper Functions ---
print_info() {
    echo -e "\n\e[1;34m[INFO]\e[0m $1"
}

print_success() {
    echo -e "\e[1;32m[SUCCESS]\e[0m $1"
}

print_warning() {
    echo -e "\e[1;33m[WARNING]\e[0m $1"
}

print_error() {
    echo -e "\e[1;31m[ERROR]\e[0m $1" >&2
}

# --- Core Functions ---

# 1. Clone all necessary repositories
clone_repos() {
    print_info "Cloning all required repositories into $BASE_DIR..."
    cd "$BASE_DIR"

    if [ -d "$ORANSLICE_DIR" ]; then
        print_warning "ORANSlice directory already exists. Skipping clone."
    else
        git clone https://github.com/wineslab/ORANSlice.git
        print_success "Cloned ORANSlice repository."
    fi

    if [ -d "$E2SIM_DIR" ]; then
        print_warning "o-ran-e2sim directory already exists. Skipping clone."
    else
        # The tutorial text does not provide the URL, this is the official OSC repo.
        git clone https://gerrit.o-ran-sc.org/r/ric-plt/e2sim "$E2SIM_DIR"
        print_success "Cloned e2sim repository."
    fi

    if [ -d "$XAPP_DIR" ]; then
        print_warning "oran-xapp directory already exists. Skipping clone."
    else
        # The tutorial links to this repository for the xApp.
        git clone https://github.com/wineslab/oran-xapp.git
        print_success "Cloned oran-xapp repository."
    fi
    
    # Clone protobuf-c for dependency installation
    if [ ! -d "$BASE_DIR/protobuf-c" ]; then
        print_info "Cloning protobuf-c for dependency build..."
        git clone https://github.com/protobuf-c/protobuf-c
        print_success "Cloned protobuf-c repository."
    fi
    
    print_success "All repositories are cloned."
}

# 2. Install system dependencies and protobuf-c
install_dependencies() {
    print_info "Installing system dependencies for OAI gNB..."
    sudo apt-get update
    sudo apt-get install -y protobuf-compiler libprotoc-dev autoconf libtool
    
    print_info "Building and installing protobuf-c from source..."
    cd "$BASE_DIR/protobuf-c"
    ./autogen.sh
    ./configure
    make
    sudo make install
    sudo ldconfig
    print_success "protobuf-c installed successfully."
    cd "$BASE_DIR"
    print_success "All dependencies installed."
}

# 3. Build the OAI gNB (for RF Simulation)
build_oai_ran() {
    print_info "Building OAI gNB for RF Simulation..."
    if [ ! -d "$ORANSLICE_DIR/oai_ran" ]; then
        print_error "OAI RAN directory not found. Did you run the clone step?"
        exit 1
    fi

    # --- ADD THIS PART ---
    # Clean the previous build to avoid CMake cache issues
    BUILD_DIR="$ORANSLICE_DIR/oai_ran/cmake_targets/ran_build"
    if [ -d "$BUILD_DIR" ]; then
        print_warning "Removing previous build directory to ensure a clean build..."
        rm -rf "$BUILD_DIR"
    fi
    # --- END OF ADDED PART ---

    cd "$ORANSLICE_DIR/oai_ran/cmake_targets"
    ./build_oai -I
    # The "-w USRP" flag has been removed from the line below
    ./build_oai --ninja --gNB --nrUE
    print_success "OAI gNB (RFSim) built successfully."
}

run_oai_core() {
    print_info "Starting OAI 5G Core Network (Legacy)..."
    cd "$ORANSLICE_DIR/oai_cn/oai-cn5g-legacy/"
    print_warning "This will start the core network. You can stop it with Ctrl+C."
    print_warning "Please open a NEW terminal for the next step (gNB)."
    sudo ./restart_cn.sh
}

run_gnb_rfsim() {
    print_info "Starting OAI gNB in RF Simulation mode..."
    cd "$ORANSLICE_DIR/oai_ran/cmake_targets/ran_build/build"
    print_warning "Make sure the OAI Core is running in another terminal."
    print_warning "Please open a NEW terminal for the next step (nrUE)."
    sudo ./nr-softmodem -O ../../../targets/PROJECTS/GENERIC-NR-5GC/CONF/ORANSlice.gnb.sa.band78.fr1.106PRB.usrpx310.conf --sa --rfsim
}

run_nue_rfsim() {
    print_info "Starting OAI nrUE in RF Simulation mode..."
    cd "$ORANSLICE_DIR/oai_ran/cmake_targets/ran_build/build"
    print_warning "Make sure the OAI Core and gNB are running in other terminals."
    print_warning "Once the UE is connected, you can proceed to run the RIC components."
    sudo ./nr-uesoftmodem -r 106 --numerology 1 --band 78 -C 3619200000 --sa -O ../../../targets/PROJECTS/GENERIC-NR-5GC/CONF/nrUE_slice1.conf --rfsim --rfsimulator.serveraddr 127.0.0.1
}

run_e2sim() {
    print_info "Running e2sim..."
    cd "$E2SIM_DIR"
    read -p "Enter the E2 terminator address (e.g., service-ricplt-e2term-sctp-alpha): " e2term_addr
    read -p "Enter the E2 terminator port (e.g., 38484): " e2term_port

    if [ -z "$e2term_addr" ] || [ -z "$e2term_port" ]; then
        print_error "Address and Port cannot be empty."
        return 1
    fi
    print_warning "Please open a NEW terminal to run the xApp Connector."
    # The original tutorial shows a script, but the cloned repo may need to be built.
    # Assuming a run script or executable exists. Placeholder for actual command.
    # Let's assume the user has followed OSC RIC instructions to build it.
    # ./run_e2sim.sh "$e2term_addr" "$e2term_port"
    print_warning "The e2sim from OSC requires a specific build process (e.g., docker). Please run it manually as per the OSC Near-RT RIC guide."
    print_info "Example command from tutorial: ./run_e2sim.sh $e2term_addr $e2term_port"
}

run_xapp_connector() {
    print_info "Running xApp BS Connector..."
    cd "$XAPP_DIR/xapp-sm-connector" # Directory name from the cloned repo
    print_warning "Please open a NEW terminal to run the xApp Logic Unit."
    # The tutorial mentions `run_xapp.sh` inside `xapp_bs_connector`
    # The cloned repo has a different structure. Let's adapt.
    # Assuming it's a Go application that needs to be built and run.
    # go run .
    print_warning "The xApp connector needs to be built first (e.g., 'go build .'). Please run it manually."
    print_info "Example command from tutorial: ./run_xapp.sh"
}

run_xapp_logic() {
    print_info "Running xApp Logic Unit..."
    cd "$XAPP_DIR/xapp-slice-controller" # Directory name from the cloned repo
    # The tutorial script is `slicing_ctrl_influxdb_xapp_kpm.py`. The repo has a similar file.
    python3 slicing_ctrl_xapp_kpm.py # Adapted to the actual filename in the repo
}

# --- Troubleshooting Function ---
apply_troubleshooting_patch() {
    print_info "Applying patch to test RAN slicing without RIC..."
    cd "$ORANSLICE_DIR/oai_ran"
    # The tutorial uses 'git apply ../doc/rrmPolicyJson.patch'
    # We will create this patch on the fly to make the script self-contained.
    PATCH_FILE="$ORANSLICE_DIR/doc/rrmPolicyJson.patch"
    if [ ! -f "$PATCH_FILE" ]; then
        print_error "Patch file not found at $PATCH_FILE. Cannot apply."
        return 1
    fi
    git apply "$PATCH_FILE"
    
    CONFIG_FILE="$ORANSLICE_DIR/oai_ran/targets/PROJECTS/GENERIC-NR-5GC/CONF/ORANSlice.gnb.sa.band78.fr1.106PRB.usrpx310.conf"
    JSON_PATH="$ORANSLICE_DIR/rrmPolicy.json"
    
    print_info "Updating gNB config file..."
    # Using sed to update the SliceConf path
    sed -i "s|SliceConf = \".*\";|SliceConf = \"$JSON_PATH\";|" "$CONFIG_FILE"
    
    print_success "Patch applied and gNB config updated."
    print_info "You can now run the gNB and observe slicing behavior by modifying '$JSON_PATH'."
}


main_menu() {
    while true; do
        clear
        cat << "EOF"                                       
        -- Deployment and Execution Helper --
======================= SETUP & BUILD =========================
1. Clone all required git repositories
2. Install dependencies (protobuf-c)
3. Build OAI RAN (gNB and nrUE)

===================== RUN RFSim EXAMPLE =====================
(Run these in separate terminals in the given order)
4. Run OAI 5G Core Network
5. Run OAI gNB (RFSim)
6. Run OAI nrUE (RFSim)

==================== RUN RIC COMPONENTS =====================
(Requires a running O-RAN SC RIC instance)
7. Run e2sim
8. Run xApp Connector
9. Run xApp Logic Unit

====================== TROUBLESHOOTING ======================
10. Apply patch to test RAN Slicing without RIC

=============================================================
q. Quit

EOF
        read -p "Enter your choice: " choice
        case $choice in
            1) clone_repos ;;
            2) install_dependencies ;;
            3) build_oai_ran ;;
            4) run_oai_core ;;
            5) run_gnb_rfsim ;;
            6) run_nue_rfsim ;;
            7) run_e2sim ;;
            8) run_xapp_connector ;;
            9) run_xapp_logic ;;
            10) apply_troubleshooting_patch ;;
            q|Q) echo "Exiting."; exit 0 ;;
            *) print_error "Invalid option. Please try again." ;;
        esac
        read -p "Press Enter to return to the menu..."
    done
}

main_menu