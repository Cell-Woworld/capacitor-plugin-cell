import type { DefineComponent } from 'vue';

export interface CellRendererProps {
  layout: any[];
  methodList?: any[];
  userData?: any;
}

export declare const CellRenderer: DefineComponent<CellRendererProps>;
export default CellRenderer;

export declare function validateInAllFields(ELEM_PAIR: any[], msgDialog: any): boolean;
export declare function collectAllValues(groupObj: any, output: Record<string, any>, keymap: Record<string, string>): void;
export declare function checkBoundary(output: Record<string, any>, BOUNDARY_MAP: any): void;
