const searchIndex = [
  { title: 'Getting Started', desc: 'Install VectorForge and make your first call', href: 'docs.html#getting-started' },
  { title: 'LieGroupKinematics', desc: 'Rotations, poses, and slerp on Lie groups', href: 'docs.html#lie-group-kinematics' },
  { title: 'SpectralLinearAlgebra', desc: 'SVD, eigen decompositions, and linear solves', href: 'docs.html#spectral-linear-algebra' },
  { title: 'BayesianStateEstimation', desc: 'EKF and UKF state estimation', href: 'docs.html#bayesian-state-estimation' },
  { title: 'DifferentialPathGeometry', desc: 'Splines and path geometry', href: 'docs.html#differential-path-geometry' },
  { title: 'AutomaticDifferentiation', desc: 'Gradients by dual numbers', href: 'docs.html#automatic-differentiation' },
  { title: 'RigidBodyDynamics', desc: 'Rigid body integration', href: 'docs.html#rigid-body-dynamics' },
  { title: 'NumericalOptimization', desc: 'BFGS and line search', href: 'docs.html#numerical-optimization' },
  { title: 'TrajectoryPlanning', desc: 'Motion profiles and trajectories', href: 'docs.html#trajectory-planning' },
  { title: 'NumericalIntegration', desc: 'Adaptive ODE integration', href: 'docs.html#numerical-integration' },
  { title: 'FourierAnalysis', desc: 'FFT, spectra, and windows', href: 'docs.html#fourier-analysis' },
  { title: 'ControlTheory', desc: 'LQR, controllability, and PID', href: 'docs.html#control-theory' },
  { title: 'ProbabilityDistributions', desc: 'PDFs, CDFs, and quantiles', href: 'docs.html#probability-distributions' },
  { title: 'Scientific Extensions', desc: 'Fifteen domain folders beyond the core', href: 'docs.html#extensions' },
  { title: 'Install', desc: 'Rojo and manual copy steps', href: 'install.html' },
  { title: 'Download', desc: 'Get the latest source', href: 'download.html' },
];

const modal = document.getElementById('search-modal');
const input = document.getElementById('search-input');
const results = document.getElementById('search-results');

function renderResults(query) {
  const q = query.trim().toLowerCase();
  const matches = searchIndex.filter(item =>
    !q || item.title.toLowerCase().includes(q) || item.desc.toLowerCase().includes(q));
  if (!matches.length) {
    results.innerHTML = '<div class="modal-empty">No results found</div>';
    return;
  }
  results.innerHTML = matches.map(item =>
    `<a class="modal-item" href="${item.href}"><span class="modal-item-title">${item.title}</span><span class="modal-item-desc">${item.desc}</span></a>`
  ).join('');
}

function openSearch() {
  modal.hidden = false;
  input.value = '';
  renderResults('');
  input.focus();
}

function closeSearch() {
  modal.hidden = true;
}

document.querySelectorAll('[data-search-open]').forEach(el => el.addEventListener('click', openSearch));
modal.addEventListener('click', e => { if (e.target === modal) closeSearch(); });
input.addEventListener('input', () => renderResults(input.value));
document.addEventListener('keydown', e => {
  if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') {
    e.preventDefault();
    modal.hidden ? openSearch() : closeSearch();
  }
  if (e.key === 'Escape') closeSearch();
});

document.querySelectorAll('[data-faq]').forEach(btn => {
  btn.addEventListener('click', () => {
    const answer = btn.nextElementSibling;
    answer.hidden = !answer.hidden;
  });
});
