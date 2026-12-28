function official_jnd_extract(outdir)
metric_par = hdrvdp_parse_options({});
pn = create_pn_jnd(metric_par);
for k=1:2
  pn.jnd{k}=pn.jnd{k}*metric_par.sensitivity_correction;
  assert(numel(pn.Y{k})==2048 && all(isfinite(pn.jnd{k})) && all(diff(pn.Y{k})>0));
  writebin(fullfile(outdir,sprintf("jnd%d.bin",k)), [pn.Y{k}(:),pn.jnd{k}(:)]);
end
[lambda,LMSR_S]=load_spectral_resp("log_cone_smith_pokorny_1975.csv");
LMSR_S(LMSR_S==0)=min(LMSR_S(:));
LMSR_S=10.^LMSR_S;
[~,ROD_S]=load_spectral_resp("cie_scotopic_lum.txt");
LMSR_S(:,4)=ROD_S;
files={"d65.csv","emission_spectra_ccfl-lcd.csv","emission_spectra_led-lcd.csv","emission_spectra_crt.csv"};
for j=1:numel(files)
 [~,E]=load_spectral_resp(files{j});
 if j==1, E=sum(E,2); end
 M=zeros(size(E,2),4);
 for k=1:4
  for l=1:size(E,2), M(l,k)=trapz(lambda,LMSR_S(:,k).*E(:,l)); end
 end
 assert(all(isfinite(M(:))));
 writebin(fullfile(outdir,sprintf("matrix%d.bin",j)),M.');
end
end
function writebin(path,x)
 f=fopen(path,"wb","ieee-le"); assert(f>=0); n=fwrite(f,x,"double"); fclose(f); assert(n==numel(x));
end
function [Y jnd] = build_jndspace_from_S(l,S)

L = 10.^l;
dL = zeros(size(L));

for k=1:length(L)
    thr = L(k)/S(k);

    % Different than in the paper because integration is done in the log
    % domain - requires substitution with a Jacobian determinant
    dL(k) = 1/thr * L(k) * log(10);
end

Y = l;
jnd = cumtrapz( l, dL );

end

function pn = create_pn_jnd( metric_par )
% Create lookup tables for intensity -> JND mapping

c_l = logspace( -5, 5, 2048 );

s_A = hdrvdp_joint_rod_cone_sens( c_l, metric_par );
s_R = hdrvdp_rod_sens( c_l, metric_par ) * 10.^metric_par.rod_sensitivity;

% s_C = s_L = S_M
s_C = 0.5 * interp1( c_l, max(s_A-s_R, 1e-3), min( c_l*2, c_l(end) ) );

pn = struct();

[pn.Y{1} pn.jnd{1}] = build_jndspace_from_S( log10(c_l), s_C );
[pn.Y{2} pn.jnd{2}] = build_jndspace_from_S( log10(c_l), s_R );

end
