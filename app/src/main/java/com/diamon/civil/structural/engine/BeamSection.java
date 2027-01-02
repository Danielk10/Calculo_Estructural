package com.diamon.civil.structural.engine;

/** B31 RECT equivalent for elastic axial and in-plane bending stiffness. */
public final class BeamSection {
    private BeamSection() {}

    public static double[] rectangleMetres(double areaMm2, double izMm4) {
        if (!Double.isFinite(areaMm2) || !Double.isFinite(izMm4) || areaMm2 <= 0 || izMm4 <= 0) {
            throw new IllegalArgumentException("Invalid beam area or in-plane inertia");
        }
        // A = b*h and Iz = A*h²/12. Out-of-plane bending and torsion remain approximations.
        double height = Math.sqrt(12.0 * izMm4 / areaMm2);
        return new double[]{areaMm2 / height / 1000, height / 1000};
    }
}
