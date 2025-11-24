import argparse
import gurobipy as gp
from gurobipy import GRB
import numpy as np
import h5py
import os

def extract_milp_data_from_model(model):
    print("Extracting problem data from Gurobi model...")
    model.update()

    all_vars = model.getVars()
    bin_idx = []
    bin_vars = []
    cont_idx = []
    cont_vars = []
    for i, v in enumerate(all_vars):
        if v.VType == GRB.BINARY:
            bin_idx.append(i)
            bin_vars.append(v)
        elif v.VType == GRB.INTEGER and v.UB == 1 and v.LB == 0:
            bin_idx.append(i)
            bin_vars.append(v)
        else:
            cont_idx.append(i)
            cont_vars.append(v)

    n_bin = len(bin_vars)
    n_cont = len(cont_vars)

    # 2. Get objective vectors c_I, c_C
    c_I = np.array([v.Obj for v in bin_vars])
    c_C = np.array([v.Obj for v in cont_vars])

    L = np.zeros(n_cont + n_bin)
    U = np.zeros(n_cont + n_bin)
    
    # relax the original binary variables to [0, 1]
    for i in range(n_bin):
        idx = bin_idx[i]
        L[idx] = 0.0
        U[idx] = 1.0
    
    for i in range(n_cont):
        idx = cont_idx[i]
        var = cont_vars[i]
        L[idx] = var.LB if var.LB > -GRB.INFINITY else -GRB.INFINITY
        U[idx] = var.UB if var.UB < GRB.INFINITY else GRB.INFINITY

    # for all constraints, build AL, AU, s.t. AL <= Ax <= AU
    constraints = model.getConstrs()
    A = model.getA()
    num_constr = len(constraints)
    AL = np.zeros(num_constr)
    AU = np.zeros(num_constr)
    
    for i, constr in enumerate(constraints):
        if constr.Sense == GRB.LESS_EQUAL:
            AL[i] = -GRB.INFINITY
            AU[i] = constr.RHS
        elif constr.Sense == GRB.GREATER_EQUAL:
            AL[i] = constr.RHS
            AU[i] = GRB.INFINITY
        elif constr.Sense == GRB.EQUAL:
            AL[i] = constr.RHS
            AU[i] = constr.RHS
        else:
            print(f"Warning: Unknown constraint sense {constr.Sense} encountered.")

    
    res = {
        "c_I": c_I, "c_C": c_C,
        "c": np.array([v.Obj for v in all_vars]),
        "AL": AL, "AU": AU,
        "I_Idx": bin_idx, "C_Idx": cont_idx,
        "L": L, "U": U,
        "A": A,
    }
    
    return res


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Run MILP optimization")
    parser.add_argument("--instance", type=str, default="case1354pegase", help="Path to the MPS file")
    parser.add_argument("--presolve", action='store_true', help="Whether to presolve the model before extraction")
    parser.add_argument("--folder", type=str, default=".", help="Folder containing MPS files")
    args = parser.parse_args()

    print("======================= Python MILP Data Extraction =======================")
    print(f"Running MILP optimization for instance: {args.instance}, presolve={args.presolve}")
    instance = args.instance
    
    mps_filepath = f"{args.folder}/{instance}.mps"
    presolve_filepath = f"{args.folder}/{instance}_presolved.mps"
    
    if args.presolve:
        print(f"Presolved model not found. Presolving and saving to {presolve_filepath}")
        m = gp.read(mps_filepath)
        # m.setParam('Presolve', 1) 
        m = m.presolve()
        m.update()
        m.write(presolve_filepath)
        
        with open(f"presolve_time.txt", "w") as f:
            f.write(f"{m.Runtime}")
    else:
        print(f"Loading model from {mps_filepath}")
        m = gp.read(mps_filepath)
    
    instance_data = extract_milp_data_from_model(m)
    print(len(instance_data["c_I"]), len(instance_data["c_C"]), instance_data["A"].shape[0])
    
    instance_data["A"] = instance_data["A"].tocoo()

    with h5py.File('A.h5', 'w') as f:
        f.create_dataset('row', data=instance_data["A"].row)
        f.create_dataset('col', data=instance_data["A"].col)
        f.create_dataset('data', data=instance_data["A"].data)
        f.create_dataset('shape', data=instance_data["A"].shape)
        f.attrs['format'] = 'coo'
        
    with h5py.File('data.jld2', 'w') as f:
        for key, value in instance_data.items():
            if key != "A":
                f.create_dataset(key, data=value)

    print("Data extraction completed and saved to 'data.jld2' and 'A.h5'.")
    print("===========================================================================")