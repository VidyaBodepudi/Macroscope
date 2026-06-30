# Macroscope
Macroscope — a Rust-native observability cockpit for Apple Silicon. See what your Mac is really doing. 

Current difficulties:

Getting resource paramteres and consumption metrics from the ANE. This data stream effectively doesn't exist nor does Apple surface this from the kernel so it's a total guess.
Getting any sort of information to guestimate resource utilization from from infiniband when RDMA is detected. This is a cool to know thing and not a first-class feature but i'm adding it in anyways since RMDA is an up and coming way to leverage local mac installations. 

June 29 update - CURSE YOU APPLE FOR CREATING UNDOCUMENTED PATHS RESTRICTED BEHIND YOUR CRYPTOGRAPHIC SIGNATURES. LOOKING AT YOU D3DMEETAL!
