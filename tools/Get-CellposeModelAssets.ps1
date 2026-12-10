@{
    Required = @{
        'cellpose3' = @(
            'cyto3', 'nucleitorch_0', 'cyto2_cp3', 'tissuenet_cp3', 'livecell_cp3', 'deepbacs_cp3',
            'yeast_PhC_cp3', 'yeast_BF_cp3', 'bact_phase_cp3', 'bact_fluor_cp3',
            'size_cyto3.npy', 'size_nucleitorch_0.npy'
        )
        'cellpose-sam' = @('cpsam_v2', 'cpdino', 'cpdino-vitb')
    }
    Retired = @{
        'cellpose3' = @(
            'cytotorch_0', 'cyto2torch_0', 'size_cytotorch_0.npy', 'size_cyto2torch_0.npy',
            'CP', 'CPx', 'TN1', 'TN2', 'TN3', 'LC1', 'LC2', 'LC3', 'LC4', 'style_choice.npy',
            'tissuenet', 'livecell', 'general', 'cyto_0', 'nuclei_0', 'size_cyto_0.npy', 'size_nuclei_0.npy',
            'transformer_cp3', 'neurips_*'
        )
        'cellpose-sam' = @('cpsam')
    }
}